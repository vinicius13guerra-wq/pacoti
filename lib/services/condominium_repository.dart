import 'dart:math';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../utils/sql_fallback.dart';
import 'condo_context.dart';
import 'profile_repository.dart';

/// Condomínios multi-tenant (F1 — extraído de `SupabaseService`).
//
// --- Condomínios (multi-tenant) ---
///
/// Cada condomínio só enxerga os seus moradores e encomendas. O
/// isolamento é feito nas queries do app (filtro por condominio_id);
/// o RLS não foi alterado. O condomínio do usuário logado fica em
/// cache por usuário (trocou de conta, recarrega). Antes da migration
/// 001_condominios.sql rodar, ou sem condomínio no perfil, o filtro
/// não é aplicado (comportamento legado).
class CondominiumRepository {
  static final CondominiumRepository _instance =
      CondominiumRepository._internal();
  factory CondominiumRepository() => _instance;
  CondominiumRepository._internal();

  CondoContext get _context => CondoContext();

  /// Condomínio do usuário logado (null = sem condomínio). Carrega o
  /// perfil uma vez e guarda em cache.
  Future<String?> ensureCurrentCondominiumId() async {
    final uid = ProfileRepository().currentUser?.id;
    if (uid == null) return null;
    if (_context.condoLoaded && _context.cachedCondoUid == uid) {
      return _context.cachedCondoId;
    }
    final profile = await ProfileRepository().getCurrentUserProfile();
    _context.cacheCondoId(profile?.condominioId, uid);
    return _context.cachedCondoId;
  }

  /// Limpa o cache do condomínio (usar ao sair da conta).
  void clearCondominiumCache() {
    _context.clear();
  }

  /// Vincula o usuário logado a um condomínio (e atualiza o cache).
  Future<void> setCurrentUserCondominium(String condoId) async {
    final user = ProfileRepository().currentUser;
    if (user == null) throw Exception('Usuário não autenticado');
    await ProfileRepository().updateUserProfile(user.id, {
      'condominio_id': condoId,
    });
    _context.cacheCondoId(condoId, user.id);
  }

  /// Dados do condomínio atual (nome e código de convite), para exibir
  /// em Ajustes. Null quando não há condomínio.
  Future<Map<String, dynamic>?> getCurrentCondominium() async {
    final condoId = await ensureCurrentCondominiumId();
    if (condoId == null) return null;
    try {
      final row = await Supabase.instance.client
          .from('condominios')
          .select()
          .eq('id', condoId)
          .maybeSingle();
      return row == null ? null : Map<String, dynamic>.from(row as Map);
    } catch (_) {
      return null;
    }
  }

  /// Busca um condomínio pelo código de convite (sem diferenciar
  /// maiúsculas/minúsculas). Null quando não existe. A validação é
  /// feita no banco (RPC validate_invite_code): anônimo não lê mais
  /// a tabela condominios (C1). Erro claro quando o SQL 005 ainda
  /// não foi rodado.
  Future<Map<String, dynamic>?> getCondominiumByInviteCode(String code) async {
    final normalized = code.trim().toUpperCase();
    if (normalized.isEmpty) return null;
    try {
      final rows = await SqlFallback.rpc(
        Supabase.instance.client,
        'validate_invite_code',
        {'p_codigo': normalized},
      );
      final list = rows as List;
      if (list.isEmpty) return null;
      return Map<String, dynamic>.from(list.first as Map);
    } on MissingSqlException {
      rethrow;
    } catch (_) {
      return null;
    }
  }

  /// Aloca o próximo código sequencial do condomínio (1, 2, 3...),
  /// único dentro do condomínio e compartilhado por porteiros e
  /// moradores. A alocação é feita pela função next_codigo no banco
  /// (UPDATE atômico com trava de linha): dois cadastros ao mesmo
  /// tempo nunca pegam o mesmo número. NÃO calcular max+1 no app.
  /// Erro claro quando a função ainda não existe (falta rodar o SQL
  /// novo da migration 002 no Supabase).
  Future<int> allocateCodigo(String condoId) async {
    final result = await SqlFallback.rpc(
      Supabase.instance.client,
      'next_codigo',
      {'p_condo': condoId},
    );
    return (result as num).toInt();
  }

  /// Cria um condomínio com um código de convite aleatório de 6
  /// caracteres alfanuméricos maiúsculos (sem caracteres ambíguos como
  /// 0/O e 1/I). Em caso de colisão de código, tenta outro.
  ///
  /// Só o admin_master chama este método (a trava está nas telas que
  /// chamam: AdminScreen e CondoSetupScreen — o RLS de INSERT em
  /// condominios está aberto para anon, então não há trava no banco).
  /// Grava criado_por com o uid de quem criou (coluna criada em
  /// 22/12/2026); se ela ainda não existir no banco, tenta sem ela.
  Future<Map<String, dynamic>> createCondominium(String name) async {
    final trimmed = name.trim();
    if (trimmed.isEmpty) throw ArgumentError('Informe o nome do condomínio');
    const chars = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
    final rnd = Random.secure();
    for (var attempt = 0; attempt < 5; attempt++) {
      final code = List.generate(
        6,
        (_) => chars[rnd.nextInt(chars.length)],
      ).join();
      try {
        // Código repetido ou coluna criado_por ausente: se for a
        // coluna, tenta sem ela; se for o código, tenta outro.
        final row = await SqlFallback.runOrFallback<Map<String, dynamic>>(
          operation: () async {
            final inserted = await Supabase.instance.client
                .from('condominios')
                .insert({
                  'nome': trimmed,
                  'codigo_convite': code,
                  if (ProfileRepository().currentUser?.id != null)
                    'criado_por': ProfileRepository().currentUser!.id,
                })
                .select()
                .single();
            return Map<String, dynamic>.from(inserted as Map);
          },
          missingToken: 'criado_por',
          fallback: () async {
            final inserted = await Supabase.instance.client
                .from('condominios')
                .insert({'nome': trimmed, 'codigo_convite': code})
                .select()
                .single();
            return Map<String, dynamic>.from(inserted as Map);
          },
        );
        return row;
      } catch (_) {
        // Código repetido: tenta gerar outro.
      }
    }
    throw Exception('Não foi possível criar o condomínio. Tente novamente.');
  }
}
