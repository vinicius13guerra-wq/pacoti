import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:pacoti/models/user_role.dart';
import 'package:pacoti/screens/tracking_screen.dart';
import 'package:pacoti/services/role_service.dart';

/// Stub: lista vazia para tudo — a AppBar renderiza com ou sem
/// pacotes, então o teste não depende de dados (mesmo padrão do
/// tracking_chips_test.dart).
class _EmptyHttpClient extends http.BaseClient {
  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    return http.StreamedResponse(
      Stream.value(utf8.encode('[]')),
      200,
      headers: {'content-type': 'application/json'},
    );
  }
}

void main() {
  final roles = RoleService();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  tearDown(() => roles.clear());

  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    await Supabase.initialize(
      url: 'https://test.supabase.co',
      publishableKey: 'test-publishable-key',
      httpClient: _EmptyHttpClient(),
    );
  });

  Future<void> _pumpTracking(WidgetTester tester) async {
    await tester.pumpWidget(const MaterialApp(home: TrackingScreen()));
    await tester.pump();
  }

  // Task 3 (1.0.40+41): REVERSÃO da Task 8 (1.0.38+39) — opção A
  // (Vinicius, 02/01): o porteiro PERDE a exclusão de pacotes. O
  // botão da AppBar ('Excluir encomendas') é o controle visível com
  // lista vazia; swipe, long-press e _enterSelectionMode leem o
  // MESMO getter (_canDeletePackages -> canDeletePackages), então o
  // unitário de role_service_test.dart cobre os três junto —
  // verificado no HEAD 020f49b (tracking_screen.dart:104, 368, 387,
  // 417, 791). Falha antes da task (o botão aparece para o
  // porteiro) e passa depois.
  testWidgets('porteiro nao ve o botao de excluir encomendas',
      (tester) async {
    roles.setRoleForTest(UserRole.porteiro);
    await _pumpTracking(tester);
    expect(find.byTooltip('Excluir encomendas'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('admin_condominio ve o botao de excluir encomendas',
      (tester) async {
    roles.setRoleForTest(UserRole.adminCondominio);
    await _pumpTracking(tester);
    expect(find.byTooltip('Excluir encomendas'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('admin_master ve o botao de excluir encomendas',
      (tester) async {
    roles.setRoleForTest(UserRole.adminMaster);
    await _pumpTracking(tester);
    expect(find.byTooltip('Excluir encomendas'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('morador nao ve o botao de excluir encomendas',
      (tester) async {
    roles.setRoleForTest(UserRole.morador);
    await _pumpTracking(tester);
    expect(find.byTooltip('Excluir encomendas'), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
