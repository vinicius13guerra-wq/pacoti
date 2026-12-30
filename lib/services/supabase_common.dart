/// Shared vocabulary for the repositories split out of
/// `SupabaseService` (F1): the column lists every repository reads,
/// the `BlockedAccountException` callers catch, and the search
/// normalizer two repositories use. One definition, no second copy.
library;

/// Exceção de conta desativada (S1, migration 009): o usuário foi
/// excluído (ou o condomínio dele) e o Auth uid está em
/// usuarios_bloqueados. O login/splash deve deslogar e mostrar a
/// mensagem, sem recriar o perfil.
class BlockedAccountException implements Exception {
  const BlockedAccountException();

  @override
  String toString() =>
      'Esta conta foi desativada. Fale com o síndico ou com o '
      'administrador do condomínio.';
}

/// Colunas lidas de moradores (sem pin_hash) e de protocolos (sem
/// codigo_retirada): o PIN e o código de retirada nunca vêm em
/// listagens — a validação é feita no banco por RPC (C3/C4).
abstract final class SupabaseColumns {
  static const residentColumns =
      'id, nome, sobrenome, whatsapp, bloco, apartamento, link_token, created_at, updated_at';
  static const packageColumns =
      'id, morador_id, codigo_encomenda, tipo_entrega_id, tipo_entrega_outro, '
      'foto_url, status, data_recebimento, data_entrega, observacoes, '
      'created_at, updated_at, last_notified_at, destinatario, '
      'retirante_nome, retirante_documento, retirante_tipo, '
      'retirante_autorizado_por, retirada_metodo, assinatura_url, '
      'foto_entrega_url, entregue_por, registrado_por, registrado_por_nome, '
      'observacao_entrega, '
      'confirmacao_pendente, contestada_em, contestacao_motivo, '
      'notificacao_status, notificacao_erro';
  static const packageSelect =
      '$packageColumns, morador:moradores($residentColumns), '
      'tipo_entrega:tipos_entrega(nome)';
}

/// Normaliza texto para busca: minúsculas e sem acento, para
/// "João" ser achado por "joao" e vice-versa.
String normalizeSearchText(dynamic value) {
  const accents = 'áàâãäéèêëíìîïóòôõöúùûüçñÁÀÂÃÄÉÈÊËÍÌÎÏÓÒÔÕÖÚÙÛÜÇÑ';
  const plain = 'aaaaaeeeeiiiiooooouuuucnAAAAAEEEEIIIIOOOOOUUUUCN';
  var s = value.toString().toLowerCase();
  for (var i = 0; i < accents.length; i++) {
    s = s.replaceAll(accents[i], plain[i]);
  }
  return s;
}
