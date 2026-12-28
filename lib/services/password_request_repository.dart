import 'package:supabase_flutter/supabase_flutter.dart';

import '../utils/app_datetime.dart';
import '../utils/sql_fallback.dart';
import 'profile_repository.dart';

/// Solicitações de redefinição de senha (F1 — extraído de
/// `SupabaseService`). Fica separado do `ProfileRepository`: é o
/// fluxo de aprovação do síndico/master sobre a tabela
/// solicitacoes_senha, não o perfil do usuário logado.
//
// --- Solicitações de redefinição de senha (U1, migration 011) ---
//
///
/// Sem e-mail/SMS: o porteiro pede no login e o síndico/master
/// aprova na área do admin. Sem o SQL 011 rodado, a RPC não
/// existe e solicitarRedefinicaoSenha lança uma mensagem clara.
class PasswordRequestRepository {
  static final PasswordRequestRepository _instance =
      PasswordRequestRepository._internal();
  factory PasswordRequestRepository() => _instance;
  PasswordRequestRepository._internal();

  /// Pede a redefinição de senha (login, sem estar logado): resolve
  /// o condomínio e o usuário pelos códigos. Devolve true quando o
  /// pedido foi registrado (ou já existia um pendente).
  Future<bool> solicitarRedefinicaoSenha({
    required String condoCode,
    required int codigo,
  }) async {
    try {
      final raw = await SqlFallback.rpc(
        Supabase.instance.client,
        'solicitar_redefinicao_senha',
        {'p_codigo_condominio': condoCode, 'p_codigo': codigo},
      );
      final map = raw is Map<String, dynamic>
          ? raw
          : raw is Map
              ? Map<String, dynamic>.from(raw)
              : <String, dynamic>{};
      return map['ok'] == true;
    } on MissingSqlException {
      rethrow;
    } on PostgrestException catch (e) {
      throw Exception(e.message);
    }
  }

  /// Pedidos de redefinição pendentes. O RLS (011) já restringe:
  /// o síndico vê só o condomínio dele, o master vê todos.
  Future<List<Map<String, dynamic>>> listPasswordRequests() async {
    try {
      final response = await Supabase.instance.client
          .from('solicitacoes_senha')
          .select()
          .eq('status', 'pendente')
          .order('created_at');
      return (response as List)
          .map((row) => Map<String, dynamic>.from(row as Map))
          .toList();
    } catch (_) {
      // SQL 011 não rodado: sem pedidos.
      return [];
    }
  }

  /// Resolve um pedido (aprovar ou recusar). A auditoria da
  /// decisão é registrada por quem chama (AdminScreen).
  Future<void> resolvePasswordRequest({
    required String requestId,
    required bool approved,
  }) async {
    final profile = await ProfileRepository().getCurrentUserProfile();
    await Supabase.instance.client
        .from('solicitacoes_senha')
        .update({
          'status': approved ? 'aprovada' : 'recusada',
          'resolvido_por': profile?.id,
          'resolvido_em': AppDateTime.nowUtcIso(),
        })
        .eq('id', requestId);
  }
}
