import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:pacoti/config/app_theme.dart';
import 'package:pacoti/main.dart';
import 'package:pacoti/models/delivery_type.dart';
import 'package:pacoti/models/package.dart';
import 'package:pacoti/models/package_status.dart';
import 'package:pacoti/models/resident.dart';
import 'package:pacoti/models/user_profile.dart';
import 'package:pacoti/widgets/package_card.dart';
import 'package:pacoti/widgets/resident_card.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets('App loads splash screen without pending timer leak',
      (WidgetTester tester) async {
    await tester.pumpWidget(const PacotiApp());
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('Pacoti'), findsWidgets);
    // Dispose tree cleanly
    await tester.pumpWidget(const SizedBox.shrink());
  });

  test('Models serialize and deserialize correctly', () {
    final now = DateTime.now().toIso8601String();
    final resident = Resident.fromJson({
      'id': 'res-1',
      'nome': 'João',
      'sobrenome': 'Silva',
      'telefone': '11999999999',
      'whatsapp': '11999999999',
      'bloco': 'A',
      'apartamento': '101',
      'created_at': now,
      'updated_at': now,
    });
    expect(resident.fullName, 'João Silva');
    expect(resident.toJson()['bloco'], 'A');

    final pkg = Package.fromJson({
      'id': 'pkg-1',
      'morador_id': 'res-1',
      'codigo_encomenda': 'BR123456',
      'tipo_entrega_id': 'type-1',
      'tipo_entrega': {'nome': 'Correios'},
      'status': 'recebido',
      'data_recebimento': now,
      'created_at': now,
      'updated_at': now,
      'morador': {
        'id': 'res-1',
        'nome': 'João',
        'sobrenome': 'Silva',
        'telefone': '11999999999',
        'bloco': 'A',
        'apartamento': '101',
        'created_at': now,
        'updated_at': now,
      },
    });
    expect(pkg.deliveryTypeName, 'Correios');
    expect(pkg.resident?.fullName, 'João Silva');

    final profile = UserProfile.fromJson({
      'id': 'usr-1',
      'nome': 'Carlos',
      'sobrenome': 'Porteiro',
      'created_at': now,
      'updated_at': now,
    });
    expect(profile.displayName, 'Carlos Porteiro');
    expect(DeliveryType.defaults.length, greaterThanOrEqualTo(6));
  });

  testWidgets('PackageCard renders status and triggers action callbacks',
      (WidgetTester tester) async {
    bool deliveredTapped = false;
    bool notifyTapped = false;
    final now = DateTime.now();

    final pkg = Package(
      id: 'pkg-1',
      residentId: 'res-1',
      packageCode: 'ML-998877',
      deliveryTypeId: 'type-1',
      deliveryTypeName: 'Mercado Livre',
      status: PackageStatus.recebido,
      receivedAt: now,
      createdAt: now,
      updatedAt: now,
      resident: Resident(
        id: 'res-1',
        name: 'Maria',
        surname: 'Souza',
        block: 'B',
        apartment: '204',
        createdAt: now,
        updatedAt: now,
      ),
    );

    await tester.pumpWidget(
      MaterialApp(
        theme: LightTheme.theme,
        home: Scaffold(
          body: PackageCard(
            package: pkg,
            showActions: true,
            onNotify: () => notifyTapped = true,
            onMarkDelivered: () => deliveredTapped = true,
          ),
        ),
      ),
    );

    expect(find.text('ML-998877'), findsOneWidget);
    expect(find.text('Mercado Livre'), findsOneWidget);
    expect(find.text('Maria Souza'), findsOneWidget);
    expect(find.text('Recebido'), findsOneWidget);

    await tester.tap(find.text('Notificar'));
    await tester.tap(find.text('Entregar'));
    expect(notifyTapped, isTrue);
    expect(deliveredTapped, isTrue);
  });

  testWidgets('ResidentCard handles empty name without RangeError',
      (WidgetTester tester) async {
    final now = DateTime.now();
    final resident = Resident(
      id: 'res-empty',
      name: '',
      surname: 'Teste',
      block: 'C',
      apartment: '302',
      createdAt: now,
      updatedAt: now,
    );

    await tester.pumpWidget(
      MaterialApp(
        theme: LightTheme.theme,
        home: Scaffold(
          body: ResidentCard(resident: resident),
        ),
      ),
    );

    expect(find.text('?'), findsOneWidget);
    expect(find.text('Bloco C, Apto 302'), findsOneWidget);
  });
}
