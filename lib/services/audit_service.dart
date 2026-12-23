import 'package:supabase_flutter/supabase_flutter.dart';

import 'supabase_service.dart';

/// Registro de operações com restrição (exclusões, redefinições de
/// senha, mudanças de papel) na tabela public.auditoria_acoes,
/// criada pela migration 007.
///
/// Tudo aqui é best-effort: se o SQL 007 ainda não foi rodado, a
/// tabela não existe e as chamadas devolvem vazio em vez de erro —
/// nunca lançam exceção, para nunca quebrar a ação que está sendo
/// registrada nem a tela que está sendo aberta.
class AuditService {
  /// Registra uma ação. Nunca lança exceção.
  ///
  /// [acao] é um dos códigos usados no app e nas RPCs da 007, ex.:
  /// 'excluir_condominio', 'excluir_usuario', 'excluir_porteiro',
  /// 'excluir_protocolo', 'redefinir_senha', 'alterar_papel'.
  /// [condominioId] é o condomínio afetado; quando omitido, usa o
  /// condomínio do perfil logado (se houver).
  static Future<void> logAction({
    required String acao,
    String? entidade,
    String? entidadeId,
    String? condominioId,
    Map<String, dynamic>? detalhes,
  }) async {
    try {
      String? atorId;
      String? atorNome;
      String? condoId = condominioId;
      try {
        final profile = await SupabaseService().getCurrentUserProfile();
        atorId = profile?.id;
        final nome = profile?.fullName.trim();
        atorNome = (nome != null && nome.isNotEmpty) ? nome : null;
        condoId ??= profile?.condominioId;
      } catch (_) {
        // Sem perfil (ex.: sessão expirada): registra sem ator.
      }
      await Supabase.instance.client.from('auditoria_acoes').insert({
        if (atorId != null) 'ator_id': atorId,
        if (atorNome != null) 'ator_nome': atorNome,
        'acao': acao,
        if (entidade != null) 'entidade': entidade,
        if (entidadeId != null) 'entidade_id': entidadeId,
        if (condoId != null) 'condominio_id': condoId,
        if (detalhes != null) 'detalhes': detalhes,
      });
    } catch (_) {
      // Best-effort: tabela inexistente (SQL 007 não rodado), sem
      // rede, sem permissão — a ação original não pode falhar por
      // causa do registro.
    }
  }

  /// Ações mais recentes, ordenadas por data decrescente.
  /// [condominioId] filtra por condomínio; null traz todos os que o
  /// usuário pode ver (o RLS da 007 restringe o síndico ao próprio
  /// condomínio). Em qualquer erro (tabela inexistente etc.),
  /// devolve [] — nunca lança.
  static Future<List<Map<String, dynamic>>> listRecent({
    String? condominioId,
    int limit = 100,
  }) async {
    try {
      var query = Supabase.instance.client
          .from('auditoria_acoes')
          .select();
      if (condominioId != null) {
        query = query.eq('condominio_id', condominioId);
      }
      final response = await query
          .order('created_at', ascending: false)
          .limit(limit);
      return (response as List)
          .map((row) => Map<String, dynamic>.from(row as Map))
          .toList();
    } catch (_) {
      return [];
    }
  }
}
