class UserProfile {
  final String id;
  final String nome;
  final String sobrenome;
  final String? avatarUrl;

  /// Condomínio do porteiro (multi-tenant): cada condomínio só enxerga
  /// os seus moradores e encomendas. Null = perfil ainda sem
  /// condomínio (precisa passar pela tela de setup do condomínio).
  final String? condominioId;

  final DateTime createdAt;
  final DateTime updatedAt;

  UserProfile({
    required this.id,
    required this.nome,
    required this.sobrenome,
    this.avatarUrl,
    this.condominioId,
    required this.createdAt,
    required this.updatedAt,
  });

  String get fullName => '$nome $sobrenome';

  String get displayName => fullName;

  factory UserProfile.fromJson(Map<String, dynamic> json) {
    return UserProfile(
      id: json['id'] as String,
      nome: json['nome'] as String,
      sobrenome: json['sobrenome'] as String,
      avatarUrl: json['avatar_url'] as String?,
      condominioId: json['condominio_id'] as String?,
      createdAt: DateTime.parse(json['created_at'] as String),
      updatedAt: DateTime.parse(json['updated_at'] as String),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'nome': nome,
      'sobrenome': sobrenome,
      'avatar_url': avatarUrl,
      if (condominioId != null) 'condominio_id': condominioId,
    };
  }

  UserProfile copyWith({
    String? id,
    String? nome,
    String? sobrenome,
    String? avatarUrl,
    String? condominioId,
    DateTime? createdAt,
    DateTime? updatedAt,
  }) {
    return UserProfile(
      id: id ?? this.id,
      nome: nome ?? this.nome,
      sobrenome: sobrenome ?? this.sobrenome,
      avatarUrl: avatarUrl ?? this.avatarUrl,
      condominioId: condominioId ?? this.condominioId,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }
}
