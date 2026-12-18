import 'delivery_proof.dart';
import 'resident.dart';

/// Parse tolerante: aceita null, string vazia ou valores parciais
/// (registros antigos no banco podem ter campos nulos).
DateTime? _parseDate(dynamic v) {
  if (v == null) return null;
  final s = v.toString().trim();
  if (s.isEmpty) return null;
  return DateTime.tryParse(s);
}

DateTime _parseDateFallback(dynamic v, DateTime fallback) {
  return _parseDate(v) ?? fallback;
}

String? _str(dynamic v) {
  if (v == null) return null;
  final s = v.toString();
  return s.isEmpty ? null : s;
}

class Package {
  final String id;
  final String? residentId; // morador_id (nullable: registros antigos)
  final String? packageCode; // codigo_encomenda
  final String? deliveryTypeId; // tipo_entrega_id (UUID)
  final String deliveryTypeName; // nome do tipo (desnormalizado para exibicao)
  final String? customDeliveryType; // tipo_entrega_outro
  final String? photoUrl; // foto_url
  final String status; // recebido | entregue | cancelado
  final DateTime receivedAt; // data_recebimento
  final DateTime? deliveredAt; // data_entrega
  final String? notes; // observacoes
  final DateTime createdAt;
  final DateTime updatedAt;

  // Joined data
  final Resident? resident;
  final DateTime? lastNotifiedAt; // ultima notificacao enviada

  /// Nome do destinatário escrito no rótulo (pode ser outra pessoa que não
  /// o morador responsável — ex.: pacote no nome de um parente).
  final String? destinatario;

  /// Código de uso único repassado ao morador para retirada por terceiros.
  final String? codigoRetirada;
  final DateTime? codigoRetiradaUsadoEm;

  /// Quem recebeu o pacote e como a entrega foi validada.
  final String? retiranteNome;
  final String? retiranteDocumento;

  /// 'morador' | 'autorizado' | 'outro' | 'funcionario'
  final String? retiranteTipo;
  final String? retiranteAutorizadoPor;

  /// 'pin' | 'codigo_retirada' | 'assinatura' | 'pin_assinatura' |
  /// 'codigo_assinatura' | 'codigo_foto_assinatura' | 'excepcional'
  final String? retiradaMetodo;
  final String? assinaturaUrl;
  final String? fotoEntregaUrl;
  final String? entreguePor;
  final String? observacaoEntrega;

  /// Confirmação do morador (janela de 24h).
  final bool confirmacaoPendente;
  final DateTime? contestadaEm;
  final String? contestacaoMotivo;

  Package({
    required this.id,
    this.residentId,
    this.packageCode,
    this.deliveryTypeId,
    required this.deliveryTypeName,
    this.customDeliveryType,
    this.photoUrl,
    required this.status,
    required this.receivedAt,
    this.deliveredAt,
    this.notes,
    required this.createdAt,
    required this.updatedAt,
    this.resident,
    this.lastNotifiedAt,
    this.destinatario,
    this.codigoRetirada,
    this.codigoRetiradaUsadoEm,
    this.retiranteNome,
    this.retiranteDocumento,
    this.retiranteTipo,
    this.retiranteAutorizadoPor,
    this.retiradaMetodo,
    this.assinaturaUrl,
    this.fotoEntregaUrl,
    this.entreguePor,
    this.observacaoEntrega,
    this.confirmacaoPendente = false,
    this.contestadaEm,
    this.contestacaoMotivo,
  });

  /// Dados de entrega agrupados (para modal/comprovante).
  DeliveryProof get deliveryProof => DeliveryProof(
        retiranteNome: retiranteNome,
        retiranteDocumento: retiranteDocumento,
        retiranteTipo: retiranteTipo,
        retiranteAutorizadoPor: retiranteAutorizadoPor,
        metodo: retiradaMetodo,
        entreguePor: entreguePor,
        observacao: observacaoEntrega,
        assinaturaPath: assinaturaUrl,
        fotoPacotePath: fotoEntregaUrl,
        confirmacaoPendente: confirmacaoPendente,
        contestadaEm: contestadaEm,
        contestacaoMotivo: contestacaoMotivo,
      );

  factory Package.fromJson(Map<String, dynamic> json) {
    // Handle joined delivery type name
    String typeName = '';
    if (json['tipo_entrega'] != null) {
      typeName = json['tipo_entrega']['nome'] as String? ?? '';
    }

    final now = DateTime.now();
    return Package(
      id: (json['id'] ?? '').toString(),
      residentId: _str(json['morador_id']),
      packageCode: _str(json['codigo_encomenda']),
      deliveryTypeId: _str(json['tipo_entrega_id']),
      deliveryTypeName: typeName,
      customDeliveryType: _str(json['tipo_entrega_outro']),
      photoUrl: _str(json['foto_url']),
      status: _str(json['status']) ?? 'recebido',
      receivedAt: _parseDateFallback(json['data_recebimento'], now),
      deliveredAt: _parseDate(json['data_entrega']),
      notes: _str(json['observacoes']),
      createdAt: _parseDateFallback(json['created_at'], now),
      updatedAt: _parseDateFallback(json['updated_at'], now),
      resident: json['morador'] is Map<String, dynamic>
          ? Resident.fromJson(json['morador'] as Map<String, dynamic>)
          : null,
      lastNotifiedAt: _parseDate(json['last_notified_at']),
      destinatario: _str(json['destinatario']),
      codigoRetirada: _str(json['codigo_retirada']),
      codigoRetiradaUsadoEm: _parseDate(json['codigo_retirada_usado_em']),
      retiranteNome: _str(json['retirante_nome']),
      retiranteDocumento: _str(json['retirante_documento']),
      retiranteTipo: _str(json['retirante_tipo']),
      retiranteAutorizadoPor: _str(json['retirante_autorizado_por']),
      retiradaMetodo: _str(json['retirada_metodo']),
      assinaturaUrl: _str(json['assinatura_url']),
      fotoEntregaUrl: _str(json['foto_entrega_url']),
      entreguePor: _str(json['entregue_por']),
      observacaoEntrega: _str(json['observacao_entrega']),
      confirmacaoPendente: json['confirmacao_pendente'] == true,
      contestadaEm: _parseDate(json['contestada_em']),
      contestacaoMotivo: _str(json['contestacao_motivo']),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'morador_id': residentId,
      'codigo_encomenda': packageCode,
      'tipo_entrega_id': deliveryTypeId,
      'tipo_entrega_outro': customDeliveryType,
      'foto_url': photoUrl,
      'status': status,
      'data_recebimento': receivedAt.toIso8601String(),
      'data_entrega': deliveredAt?.toIso8601String(),
      'observacoes': notes,
      'last_notified_at': lastNotifiedAt?.toIso8601String(),
    };
  }

  Package copyWith({
    String? id,
    String? residentId,
    String? packageCode,
    String? deliveryTypeId,
    String? deliveryTypeName,
    String? customDeliveryType,
    String? photoUrl,
    String? status,
    DateTime? receivedAt,
    DateTime? deliveredAt,
    String? notes,
    DateTime? createdAt,
    DateTime? updatedAt,
    Resident? resident,
    DateTime? lastNotifiedAt,
  }) {
    return Package(
      id: id ?? this.id,
      residentId: residentId ?? this.residentId,
      packageCode: packageCode ?? this.packageCode,
      deliveryTypeId: deliveryTypeId ?? this.deliveryTypeId,
      deliveryTypeName: deliveryTypeName ?? this.deliveryTypeName,
      customDeliveryType: customDeliveryType ?? this.customDeliveryType,
      photoUrl: photoUrl ?? this.photoUrl,
      status: status ?? this.status,
      receivedAt: receivedAt ?? this.receivedAt,
      deliveredAt: deliveredAt ?? this.deliveredAt,
      notes: notes ?? this.notes,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      resident: resident ?? this.resident,
      lastNotifiedAt: lastNotifiedAt ?? this.lastNotifiedAt,
    );
  }
}
