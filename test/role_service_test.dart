import 'package:flutter_test/flutter_test.dart';
import 'package:pacoti/models/user_role.dart';
import 'package:pacoti/services/role_service.dart';

void main() {
  final roles = RoleService();

  tearDown(() => roles.clear());

  // Task 8 (1.0.38+39): o porteiro exclui PACOTES (com confirmação
  // na tela), mas excluir MORADOR continua só síndico/master.
  // Falha antes da task (getters não existem) e passa depois.
  test('porteiro pode excluir pacotes, mas nao moradores', () {
    roles.setRoleForTest(UserRole.porteiro);
    expect(roles.canDeletePackages, isTrue);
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
