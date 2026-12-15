import 'resident.dart';

class Package {
  final String id;
  final String residentId;
  final String? packageCode;
  final String deliveryType;
  final String? trackingCode;
  final DateTime receivedAt;
  final String? photoUrl;
  final String status;
  final String? notifiedVia;
  final DateTime? notifiedAt;
  final DateTime? deliveredAt;
  final String? notes;
  final DateTime createdAt;
  final DateTime updatedAt;

  // Joined data
  final Resident? resident;

  Package({
    required this.id,
    required this.residentId,
    this.packageCode,
    required this.deliveryType,
    this.trackingCode,
    required this.receivedAt,
    this.photoUrl,
    required this.status,
    this.notifiedVia,
    this.notifiedAt,
    this.deliveredAt,
    this.notes,
    required this.createdAt,
    required this.updatedAt,
    this.resident,
  });

  factory Package.fromJson(Map<String, dynamic> json) {
    return Package(
      id: json['id'] as String,
      residentId: json['resident_id'] as String,
      packageCode: json['package_code'] as String?,
      deliveryType: json['delivery_type'] as String,
      trackingCode: json['tracking_code'] as String?,
      receivedAt: DateTime.parse(json['received_at'] as String),
      photoUrl: json['photo_url'] as String?,
      status: json['status'] as String,
      notifiedVia: json['notified_via'] as String?,
      notifiedAt: json['notified_at'] != null
          ? DateTime.parse(json['notified_at'] as String)
          : null,
      deliveredAt: json['delivered_at'] != null
          ? DateTime.parse(json['delivered_at'] as String)
          : null,
      notes: json['notes'] as String?,
      createdAt: DateTime.parse(json['created_at'] as String),
      updatedAt: DateTime.parse(json['updated_at'] as String),
      resident: json['resident'] != null
          ? Resident.fromJson(json['resident'])
          : null,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'resident_id': residentId,
      'package_code': packageCode,
      'delivery_type': deliveryType,
      'tracking_code': trackingCode,
      'received_at': receivedAt.toIso8601String(),
      'photo_url': photoUrl,
      'status': status,
      'notified_via': notifiedVia,
      'notified_at': notifiedAt?.toIso8601String(),
      'delivered_at': deliveredAt?.toIso8601String(),
      'notes': notes,
      'created_at': createdAt.toIso8601String(),
      'updated_at': updatedAt.toIso8601String(),
    };
  }

  Package copyWith({
    String? id,
    String? residentId,
    String? packageCode,
    String? deliveryType,
    String? trackingCode,
    DateTime? receivedAt,
    String? photoUrl,
    String? status,
    String? notifiedVia,
    DateTime? notifiedAt,
    DateTime? deliveredAt,
    String? notes,
    DateTime? createdAt,
    DateTime? updatedAt,
    Resident? resident,
  }) {
    return Package(
      id: id ?? this.id,
      residentId: residentId ?? this.residentId,
      packageCode: packageCode ?? this.packageCode,
      deliveryType: deliveryType ?? this.deliveryType,
      trackingCode: trackingCode ?? this.trackingCode,
      receivedAt: receivedAt ?? this.receivedAt,
      photoUrl: photoUrl ?? this.photoUrl,
      status: status ?? this.status,
      notifiedVia: notifiedVia ?? this.notifiedVia,
      notifiedAt: notifiedAt ?? this.notifiedAt,
      deliveredAt: deliveredAt ?? this.deliveredAt,
      notes: notes ?? this.notes,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      resident: resident ?? this.resident,
    );
  }
}
