import 'package:flutter_test/flutter_test.dart';
import 'package:pacoti/models/user_role.dart';
import 'package:pacoti/services/role_service.dart';

void main() {
  final roles = RoleService();

  tearDown(() => roles.clear());

  // Task 3 (1.0.40+41): REVERSÃO da Task 8 (1.0.38+39) — opção A
  // decidida pelo Vinicius em 02/01: o porteiro PERDE a exclusão de
  // pacotes (o gate do banco já é admin-only via SQL 030); excluir
  // MORADOR continua só síndico/master, como antes. Falha antes da
  // task (o getter ainda inclui o porteiro) e passa depois.
  test('porteiro nao pode excluir pacotes nem moradores', () {
    roles.setRoleForTest(UserRole.porteiro);
    expect(roles.canDeletePackages, isFalse);
    expect(roles.canDeleteResidents, isFalse);
  });

  test('admin_condominio pode excluir pacotes e moradores', () {
    roles.setRoleForTest(UserRole.adminCondominio);
    expect(roles.canDeletePackages, isTrue);
    expect(roles.canDeleteResidents, isTrue);
  });

  test('admin_master pode excluir pacotes e moradores', () {
    roles.setRoleForTest(UserRole.adminMaster);
    expect(roles.canDeletePackages, isTrue);
    expect(roles.canDeleteResidents, isTrue);
  });

  test('morador nao pode excluir pacotes nem moradores', () {
    roles.setRoleForTest(UserRole.morador);
    expect(roles.canDeletePackages, isFalse);
    expect(roles.canDeleteResidents, isFalse);
  });
}
