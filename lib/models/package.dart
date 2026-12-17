import 'resident.dart';

class Package {
  final String id;
  final String residentId;           // morador_id
  final String? packageCode;         // codigo_encomenda
  final String deliveryTypeId;       // tipo_entrega_id (UUID)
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
    required this.residentId,
    this.packageCode,
    required this.deliveryTypeId,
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

    return Package(
      id: json['id'] as String,
      residentId: json['morador_id'] as String,
      packageCode: json['codigo_encomenda'] as String?,
      deliveryTypeId: json['tipo_entrega_id'] as String,
      deliveryTypeName: typeName,
      customDeliveryType: json['tipo_entrega_outro'] as String?,
      photoUrl: json['foto_url'] as String?,
      status: json['status'] as String,
      receivedAt: DateTime.parse(json['data_recebimento'] as String),
      deliveredAt: json['data_entrega'] != null
          ? DateTime.parse(json['data_entrega'] as String)
          : null,
      notes: json['observacoes'] as String?,
      createdAt: DateTime.parse(json['created_at'] as String),
      updatedAt: DateTime.parse(json['updated_at'] as String),
      resident: json['morador'] != null
          ? Resident.fromJson(json['morador'])
          : null,
      lastNotifiedAt: json['last_notified_at'] != null
          ? DateTime.parse(json['last_notified_at'] as String)
          : null,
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
