class Resident {
  final String id;
  final String name;
  final String surname;
  final String phone;
  final String block;
  final String apartment;
  final String? whatsapp;
  final String? avatarUrl;
  final DateTime createdAt;
  final DateTime updatedAt;

  Resident({
    required this.id,
    required this.name,
    required this.surname,
    required this.phone,
    required this.block,
    required this.apartment,
    this.whatsapp,
    this.avatarUrl,
    required this.createdAt,
    required this.updatedAt,
  });

  String get fullName => '$name $surname';

  String get displayName => '$name $surname - Bloco $block, Apto $apartment';

  factory Resident.fromJson(Map<String, dynamic> json) {
    return Resident(
      id: json['id'] as String,
      name: json['name'] as String,
      surname: json['surname'] as String,
      phone: json['phone'] as String,
      block: json['block'] as String,
      apartment: json['apartment'] as String,
      whatsapp: json['whatsapp'] as String?,
      avatarUrl: json['avatar_url'] as String?,
      createdAt: DateTime.parse(json['created_at'] as String),
      updatedAt: DateTime.parse(json['updated_at'] as String),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'name': name,
      'surname': surname,
      'phone': phone,
      'block': block,
      'apartment': apartment,
      'whatsapp': whatsapp,
      'avatar_url': avatarUrl,
      'created_at': createdAt.toIso8601String(),
      'updated_at': updatedAt.toIso8601String(),
    };
  }

  Resident copyWith({
    String? id,
    String? name,
    String? surname,
    String? phone,
    String? block,
    String? apartment,
    String? whatsapp,
    String? avatarUrl,
    DateTime? createdAt,
    DateTime? updatedAt,
  }) {
    return Resident(
      id: id ?? this.id,
      name: name ?? this.name,
      surname: surname ?? this.surname,
      phone: phone ?? this.phone,
      block: block ?? this.block,
      apartment: apartment ?? this.apartment,
      whatsapp: whatsapp ?? this.whatsapp,
      avatarUrl: avatarUrl ?? this.avatarUrl,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }
}
