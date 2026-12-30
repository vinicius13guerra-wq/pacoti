import 'package:flutter_test/flutter_test.dart';

import 'package:pacoti/models/package.dart';
import 'package:pacoti/services/delivery_service.dart';

void main() {
  test('synthetic email is detected', () {
    expect(
      isSyntheticPacotiEmail(
        'u1@c172376573ae744cea85f21288f4db965.pacoti.app',
      ),
      isTrue,
    );
    expect(isSyntheticPacotiEmail('Lucas Guerra'), isFalse);
  });

  group('isSyntheticPacotiEmail', () {
    test('detects any address ending in .pacoti.app', () {
      expect(isSyntheticPacotiEmail('u12@cabc.pacoti.app'), isTrue);
      expect(isSyntheticPacotiEmail('alguem@pacoti.app'), isTrue);
    });

    test('does not flag real names or real emails', () {
      expect(isSyntheticPacotiEmail('Lucas Guerra'), isFalse);
      expect(isSyntheticPacotiEmail('lucas@gmail.com'), isFalse);
      expect(isSyntheticPacotiEmail('porteiro@condominio.com.br'), isFalse);
    });

    test('does not flag null or blank', () {
      expect(isSyntheticPacotiEmail(null), isFalse);
      expect(isSyntheticPacotiEmail(''), isFalse);
      expect(isSyntheticPacotiEmail('   '), isFalse);
    });
  });

  test('Package.fromJson parses registrado_por (registrar id)', () {
    final now = DateTime.now().toIso8601String();
    final pkg = Package.fromJson({
      'id': 'pkg-1',
      'tipo_entrega': {'nome': 'Correios'},
      'status': 'recebido',
      'data_recebimento': now,
      'created_at': now,
      'updated_at': now,
      'registrado_por': 'uid-registrar',
      'registrado_por_nome':
          'u1@c172376573ae744cea85f21288f4db965.pacoti.app',
    });
    expect(pkg.registradoPor, 'uid-registrar');
    expect(
      pkg.registradoPorNome,
      'u1@c172376573ae744cea85f21288f4db965.pacoti.app',
    );
    expect(isSyntheticPacotiEmail(pkg.registradoPorNome), isTrue);
  });
}
