/// Papéis do app (coluna profiles.papel).
///
/// - admin_master: Vinicius, dono do app. Vê todos os condomínios e é
///   o único que cria condomínio e promove síndicos.
/// - admin_condominio: síndico. Só o condomínio dele, somente leitura
///   por enquanto.
/// - porteiro / morador: só o condomínio deles; nunca criam condomínio.
enum UserRole {
  adminMaster('admin_master', 'Admin master'),
  adminCondominio('admin_condominio', 'Administrador do condomínio'),
  porteiro('porteiro', 'Porteiro'),
  morador('morador', 'Morador');

  const UserRole(this.value, this.label);

  /// Valor gravado em profiles.papel.
  final String value;

  /// Rótulo exibido nas telas.
  final String label;

  /// Papel desconhecido ou nulo (perfil antigo, sem papel) vira
  /// porteiro — o comportamento mais restritivo que já existia.
  static UserRole fromString(String? value) {
    return UserRole.values.firstWhere(
      (r) => r.value == value,
      orElse: () => UserRole.porteiro,
    );
  }

  /// Só o master cria condomínio.
  bool get canCreateCondominium => this == UserRole.adminMaster;

  /// Só o master promove/rebaixa administradores de condomínio.
  bool get canManageCondominiumUsers => this == UserRole.adminMaster;
}
