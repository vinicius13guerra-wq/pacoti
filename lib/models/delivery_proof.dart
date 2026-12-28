/// Dados da entrega de uma encomenda ao morador.
///
/// Guarda quem retirou, como a entrega foi validada e os comprovantes
/// (assinatura, foto do pacote com a pessoa). Também registra a contestação
/// do morador ("não recebi") dentro da janela de confirmação.
class DeliveryProof {
  final String? retiranteNome;
  final String? retiranteDocumento;

  /// 'morador' | 'autorizado' | 'outro' | 'funcionario'
  final String? retiranteTipo;
  final String? retiranteAutorizadoPor;

  /// 'pin' | 'codigo_retirada' | 'assinatura' | 'pin_assinatura' |
  /// 'codigo_assinatura' | 'codigo_foto_assinatura' | 'excepcional'
  final String? metodo;
  final String? entreguePor;
  final String? observacao;
  final String? assinaturaPath;
  final String? fotoPacotePath;
  final bool confirmacaoPendente;
  final DateTime? contestadaEm;
  final String? contestacaoMotivo;

  DeliveryProof({
    this.retiranteNome,
    this.retiranteDocumento,
    this.retiranteTipo,
    this.retiranteAutorizadoPor,
    this.metodo,
    this.entreguePor,
    this.observacao,
    this.assinaturaPath,
    this.fotoPacotePath,
    this.confirmacaoPendente = false,
    this.contestadaEm,
    this.contestacaoMotivo,
  });

  factory DeliveryProof.fromJson(Map<String, dynamic> json) {
    DateTime? d(Object? v) =>
        v == null ? null : DateTime.tryParse(v.toString());
    return DeliveryProof(
      retiranteNome: json['retirante_nome'] as String?,
      retiranteDocumento: json['retirante_documento'] as String?,
      retiranteTipo: json['retirante_tipo'] as String?,
      retiranteAutorizadoPor: json['retirante_autorizado_por'] as String?,
      metodo: json['retirada_metodo'] as String?,
      entreguePor: json['entregue_por'] as String?,
      observacao: json['observacao_entrega'] as String?,
      assinaturaPath: json['assinatura_url'] as String?,
      fotoPacotePath: json['foto_entrega_url'] as String?,
      confirmacaoPendente: json['confirmacao_pendente'] == true,
      contestadaEm: d(json['contestada_em']),
      contestacaoMotivo: json['contestacao_motivo'] as String?,
    );
  }

  /// Rótulo legível do método de validação.
  String get metodoLabel {
    switch (metodo) {
      case 'codigo_retirada':
        return 'Código de retirada';
      case 'pin':
        return 'PIN do morador';
      case 'assinatura':
        return 'Assinatura';
      case 'pin_assinatura':
        return 'PIN + assinatura';
      case 'codigo_assinatura':
        return 'Código de retirada + assinatura';
      case 'codigo_foto_assinatura':
        return 'Código + foto do pacote + assinatura';
      case 'excepcional':
        return 'Retirada excepcional (justificada)';
      default:
        return metodo ?? 'Registro simples';
    }
  }

  /// 'Confirmada' | 'Aguardando confirmação do morador' | 'Contestada'
  String get statusLabel {
    if (contestadaEm != null) return 'Contestada pelo morador';
    if (confirmacaoPendente) return 'Aguardando confirmação do morador';
    return 'Confirmada';
  }

  Map<String, dynamic> toJson() => {
        'retirante_nome': retiranteNome,
        'retirante_documento': retiranteDocumento,
        'retirante_tipo': retiranteTipo,
        'retirante_autorizado_por': retiranteAutorizadoPor,
        'retirada_metodo': metodo,
        'entregue_por': entreguePor,
        'observacao_entrega': observacao,
        'assinatura_url': assinaturaPath,
        'foto_entrega_url': fotoPacotePath,
        'confirmacao_pendente': confirmacaoPendente,
        // UTC com 'Z': um DateTime local sem offset seria lido pelo
        // timestamptz como UTC e a contestação apareceria deslocada
        // em ~3h — mesmo padrão das demais escritas do app.
        'contestada_em': contestadaEm?.toUtc().toIso8601String(),
        'contestacao_motivo': contestacaoMotivo,
      };
}

/// Morador autorizado a retirar encomendas em nome do titular.
class AuthorizedPerson {
  final String id;
  final String residentId;
  final String nome;
  final String? parentesco;
  final String? telefone;
  final bool ativo;

  AuthorizedPerson({
    required this.id,
    required this.residentId,
    required this.nome,
    this.parentesco,
    this.telefone,
    this.ativo = true,
  });

  factory AuthorizedPerson.fromJson(Map<String, dynamic> json) {
    return AuthorizedPerson(
      id: json['id'] as String,
      residentId: json['morador_id'] as String,
      nome: (json['nome'] ?? '').toString(),
      parentesco: json['parentesco'] as String?,
      telefone: json['telefone'] as String?,
      ativo: json['ativo'] != false,
    );
  }
}
