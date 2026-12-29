import 'package:supabase_flutter/supabase_flutter.dart';

import '../config/supabase_config.dart';
import '../utils/app_datetime.dart';

/// Notificações de encomendas (F1 — extraído de `SupabaseService`).
class NotificationRepository {
  static final NotificationRepository _instance =
      NotificationRepository._internal();
  factory NotificationRepository() => _instance;
  NotificationRepository._internal();

  /// IDs dos pacotes que já têm ao menos um registro de notificação
  /// (tabela notificacoes, coluna protocolo_id). Usado para avisar no
  /// WhatsApp só as encomendas ainda não avisadas, sem repetição.
  /// Em caso de erro na consulta, devolve vazio (avisa todas, como
  /// antes) em vez de bloquear a notificação.
  Future<Set<String>> getNotifiedPackageIds(List<String> packageIds) async {
    if (packageIds.isEmpty) return {};
    try {
      final response = await Supabase.instance.client
          .from(SupabaseConfig.notificationsTable)
          .select('protocolo_id')
          .inFilter('protocolo_id', packageIds);
      return (response as List)
          .map((r) => (r['protocolo_id'] ?? '').toString())
          .where((s) => s.isNotEmpty)
          .toSet();
    } catch (_) {
      return {};
    }
  }

  /// Registra uma notificacao no historico e atualiza last_notified_at do pacote
  Future<void> recordNotification({
    required String packageId,
    required String residentId,
    String tipo = 'whatsapp',
    bool sucesso = true,
    String? mensagem,
  }) async {
    final now = AppDateTime.nowUtcIso();
    await Supabase.instance.client
        .from(SupabaseConfig.notificationsTable)
        .insert({
          'protocolo_id': packageId,
          'morador_id': residentId,
          'tipo': tipo,
          'sucesso': sucesso,
          'mensagem': mensagem,
        });

    // Update last_notified_at on the package
    try {
      await Supabase.instance.client
          .from(SupabaseConfig.packagesTable)
          .update({'last_notified_at': now})
          .eq('id', packageId);
    } catch (_) {
      // If column doesn't exist yet, silently ignore
    }
  }

  /// Marca o estado da última tentativa de aviso no pacote (item 6,
  /// 1.0.35+36): 'ok' limpa a falha, 'falhou' acende o selo de falha
  /// no card. Fail-open como o update acima: se a 026 ainda não
  /// rodou, a coluna não existe e o update é ignorado — o
  /// last_notified_at continua funcionando sozinho.
  Future<void> markNotifyStatus({
    required String packageId,
    required String status,
    String? error,
  }) async {
    try {
      await Supabase.instance.client
          .from(SupabaseConfig.packagesTable)
          .update({'notificacao_status': status, 'notificacao_erro': error})
          .eq('id', packageId);
    } catch (_) {
      // Coluna ainda não existe (026 pendente): ignora.
    }
  }
}
