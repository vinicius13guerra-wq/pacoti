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
  final String? residentId;          // morador_id (nullable: registros antigos)
  final String? packageCode;         // codigo_encomenda
  final String? deliveryTypeId;      // tipo_entrega_id (UUID)
  final String deliveryTypeName;     // nome do tipo (desnormalizado para exibicao)
  final String? customDeliveryType;  // tipo_entrega_outro
  final String? photoUrl;            // foto_url
  final String status;               // recebido | entregue | cancelado
  final DateTime receivedAt;         // data_recebimento
  final DateTime? deliveredAt;       // data_entrega
  final String? notes;               // observacoes
  final DateTime createdAt;
  final DateTime updatedAt;

  // Joined data
  final Resident? resident;
  final DateTime? lastNotifiedAt;    // ultima notificacao enviada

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
  });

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
