import 'package:supabase_flutter/supabase_flutter.dart';

import '../utils/app_datetime.dart';
import '../utils/sql_fallback.dart';
import 'condo_context.dart';
import 'condominium_repository.dart';
import 'session_service.dart';

/// Configurações por condomínio (F1 — extraído de
/// `SupabaseService`). Fica separado do `CondominiumRepository`:
//
// --- Configurações por condomínio (item 6, SQL 012) ---
//
/// é outro domínio (tabela configuracoes_condominio, não a
/// identidade do condomínio), com cache próprio e defaults
/// fail-open próprios.
///
/// Tabela configuracoes_condominio (uma linha por condomínio):
/// pin_fixo_habilitado (o PIN de 4 dígitos do morador vale no
/// condomínio) e logout_horas (tempo do turno do porteiro).
/// Fail-open com os defaults atuais (PIN ligado, 12h) quando a
/// tabela ainda não existe (SQL 012 não rodado) ou sem condomínio:
/// sem o SQL, o app mantém o comportamento de hoje.
class CondoSettingsRepository {
  static final CondoSettingsRepository _instance =
      CondoSettingsRepository._internal();
  factory CondoSettingsRepository() => _instance;
  CondoSettingsRepository._internal();

  CondoContext get _context => CondoContext();

  /// Configurações do condomínio atual, com cache em memória.
  /// [forceRefresh] recarrega do banco (usar depois de salvar).
  ///
  /// Item 9 (1.0.31+32): lê também turno_inicio_min (SQL 016) —
  /// a âncora do turno em minutos desde meia-noite (default 07:00
  /// = 420). [hasShiftAnchor] é false quando a coluna não existe
  /// (016 não rodado): aí a sessão usa o comportamento atual
  /// (intervalo em horas a partir do login). Se só a 016 faltar,
  /// o segundo select preserva pin/logout da 012 em vez de cair
  /// nos defaults.
  Future<CondoSettings> getCondoSettings({
    bool forceRefresh = false,
  }) async {
    if (_context.cachedSettings != null && !forceRefresh) {
      return _context.cachedSettings!;
    }
    const defaults = (
      pinEnabled: true,
      logoutHours: 12,
      shiftStartMinutes: SessionService.defaultShiftStartMinutes,
      hasShiftAnchor: false,
    );
    try {
      final condoId =
          await CondominiumRepository().ensureCurrentCondominiumId();
      if (condoId == null) return _context.cachedSettings = defaults;
      final settings = await SqlFallback.runOrFallback(
        operation: () async {
          final row = await Supabase.instance.client
              .from('configuracoes_condominio')
              .select('pin_fixo_habilitado, logout_horas, turno_inicio_min')
              .eq('condominio_id', condoId)
              .maybeSingle();
          if (row == null) return defaults;
          return (
            pinEnabled: (row['pin_fixo_habilitado'] as bool?) ?? true,
            logoutHours: (row['logout_horas'] as num?)?.toInt() ?? 12,
            shiftStartMinutes:
                (row['turno_inicio_min'] as num?)?.toInt() ??
                    SessionService.defaultShiftStartMinutes,
            hasShiftAnchor: true,
          );
        },
        missingToken: 'turno_inicio_min',
        fallback: () async {
          // SQL 016 não rodado: a coluna não existe no schema cache.
          final row = await Supabase.instance.client
              .from('configuracoes_condominio')
              .select('pin_fixo_habilitado, logout_horas')
              .eq('condominio_id', condoId)
              .maybeSingle();
          if (row == null) return defaults;
          return (
            pinEnabled: (row['pin_fixo_habilitado'] as bool?) ?? true,
            logoutHours: (row['logout_horas'] as num?)?.toInt() ?? 12,
            shiftStartMinutes: SessionService.defaultShiftStartMinutes,
            hasShiftAnchor: false,
          );
        },
      );
      return _context.cachedSettings = settings;
    } catch (_) {
      return _context.cachedSettings = defaults;
    }
  }

  /// O PIN fixo do morador está habilitado neste condomínio?
  Future<bool> isPinEnabled() async =>
      (await getCondoSettings()).pinEnabled;

  /// Salva as configurações do condomínio atual (só admin/síndico:
  /// o RLS da 012 barra os demais). Atualiza o cache em memória.
  ///
  /// Item 9 (1.0.31+32): grava também turno_inicio_min (SQL 016).
  /// Sem a 016, o upsert com a coluna nova falha (PGRST204) e o
  /// segundo upsert salva só pin/logout, como antes — o salvar não
  /// quebra por falta do SQL novo.
  Future<void> saveCondoSettings({
    required bool pinEnabled,
    required int logoutHours,
    required int shiftStartMinutes,
  }) async {
    final condoId = await CondominiumRepository().ensureCurrentCondominiumId();
    if (condoId == null) throw Exception('Sem condomínio vinculado');
    final Map<String, dynamic> data = {
      'condominio_id': condoId,
      'pin_fixo_habilitado': pinEnabled,
      'logout_horas': logoutHours,
      'turno_inicio_min': shiftStartMinutes.clamp(0, 1439),
      'updated_at': AppDateTime.nowUtcIso(),
    };
    var savedAnchor = true;
    await SqlFallback.runOrFallback<void>(
      operation: () async {
        await Supabase.instance.client
            .from('configuracoes_condominio')
            .upsert(data, onConflict: 'condominio_id');
      },
      missingToken: 'turno_inicio_min',
      fallback: () async {
        // SQL 016 não rodado: salva sem a coluna nova.
        savedAnchor = false;
        data.remove('turno_inicio_min');
        await Supabase.instance.client
            .from('configuracoes_condominio')
            .upsert(data, onConflict: 'condominio_id');
      },
    );
    _context.cachedSettings = (
      pinEnabled: pinEnabled,
      logoutHours: logoutHours,
      shiftStartMinutes: shiftStartMinutes.clamp(0, 1439),
      hasShiftAnchor: savedAnchor,
    );
  }

  /// Limpa o cache das configurações (usar ao sair da conta ou
  /// depois de salvar por fora do app).
  void clearCondoSettingsCache() {
    _context.clearSettings();
  }
}
