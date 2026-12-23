class Resident {
  final String id;
  final String name;
  final String surname;
  final String? whatsapp;
  final String? linkToken;
  final String block;
  final String apartment;
  final DateTime createdAt;
  final DateTime updatedAt;

  Resident({
    required this.id,
    required this.name,
    required this.surname,
    this.whatsapp,
    this.linkToken,
    required this.block,
    required this.apartment,
    required this.createdAt,
    required this.updatedAt,
  });

  String get fullName => '$name $surname';

  String get displayName => '$name $surname - Bloco $block, Apto $apartment';

  factory Resident.fromJson(Map<String, dynamic> json) {
    final now = DateTime.now();
    return Resident(
      id: (json['id'] ?? '').toString(),
      name: (json['nome'] ?? '').toString(),
      surname: (json['sobrenome'] ?? '').toString(),
      whatsapp: json['whatsapp']?.toString(),
      linkToken: json['link_token']?.toString(),
      block: (json['bloco'] ?? '').toString(),
      apartment: (json['apartamento'] ?? '').toString(),
      createdAt:
          DateTime.tryParse((json['created_at'] ?? '').toString()) ?? now,
      updatedAt:
          DateTime.tryParse((json['updated_at'] ?? '').toString()) ?? now,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'nome': name,
      'sobrenome': surname,
      if (whatsapp != null && whatsapp!.isNotEmpty) 'whatsapp': whatsapp,
      'bloco': block,
      'apartamento': apartment,
    };
  }

  Resident copyWith({
    String? id,
    String? name,
    String? surname,
    String? whatsapp,
    String? linkToken,
    String? block,
    String? apartment,
    DateTime? createdAt,
    DateTime? updatedAt,
  }) {
    return Resident(
      id: id ?? this.id,
      name: name ?? this.name,
      surname: surname ?? this.surname,
      whatsapp: whatsapp ?? this.whatsapp,
      linkToken: linkToken ?? this.linkToken,
      block: block ?? this.block,
      apartment: apartment ?? this.apartment,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }
}
