class Resident {
  final String id;
  final String name;
  final String surname;
  final String? phone;
  final String? whatsapp;
  final String block;
  final String apartment;
  final DateTime createdAt;
  final DateTime updatedAt;

  Resident({
    required this.id,
    required this.name,
    required this.surname,
    this.phone,
    this.whatsapp,
    required this.block,
    required this.apartment,
    required this.createdAt,
    required this.updatedAt,
  });

  String get fullName => '$name $surname';

  String get displayName => '$name $surname - Bloco $block, Apto $apartment';

  factory Resident.fromJson(Map<String, dynamic> json) {
    return Resident(
      id: json['id'] as String,
      name: json['nome'] as String,
      surname: json['sobrenome'] as String,
      phone: json['telefone'] as String?,
      whatsapp: json['whatsapp'] as String?,
      block: json['bloco'] as String,
      apartment: json['apartamento'] as String,
      createdAt: DateTime.parse(json['created_at'] as String),
      updatedAt: DateTime.parse(json['updated_at'] as String),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'nome': name,
      'sobrenome': surname,
      if (phone != null && phone!.isNotEmpty) 'telefone': phone,
      if (whatsapp != null && whatsapp!.isNotEmpty) 'whatsapp': whatsapp,
      'bloco': block,
      'apartamento': apartment,
    };
  }

  Resident copyWith({
    String? id,
    String? name,
    String? surname,
    String? phone,
    String? whatsapp,
    String? block,
    String? apartment,
    DateTime? createdAt,
    DateTime? updatedAt,
  }) {
    return Resident(
      id: id ?? this.id,
      name: name ?? this.name,
      surname: surname ?? this.surname,
      phone: phone ?? this.phone,
      whatsapp: whatsapp ?? this.whatsapp,
      block: block ?? this.block,
      apartment: apartment ?? this.apartment,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }
}
