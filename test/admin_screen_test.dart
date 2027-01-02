import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:pacoti/models/user_role.dart';
import 'package:pacoti/screens/admin_screen.dart';
import 'package:pacoti/services/role_service.dart';

/// Mesmo stub da home_screen_test: toda leitura do Supabase
/// devolve lista vazia. Sem usuário autenticado, o condomínio
/// atual não resolve — o cabeçalho mostra os fallbacks
/// ("Seu condomínio" / "Código de convite: -"); o teste prende
/// a estrutura do cabeçalho no topo da tela, não os dados.
/// Os dados reais (nome + código) são verificados no checklist
/// do telefone (Task 9 do lote).
class _EmptySupabaseHttpClient extends http.BaseClient {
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
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    await Supabase.initialize(
      url: 'https://test.supabase.co',
      publishableKey: 'test-publishable-key',
      httpClient: _EmptySupabaseHttpClient(),
    );
  });

  tearDown(() => RoleService().clear());

  // Task 3 (1.0.39+40): "Meu condomínio" tem cabeçalho com o
  // condomínio atual — nome + código de convite — no topo da tela.
  // O cartão já existia como primeiro item da seção do síndico
  // (admin_screen.dart, _condoAdminSection); o teste prende que
  // ele continua lá, como guarda contra regressão.
  testWidgets('condo admin header shows condo name and invite code',
      (tester) async {
    RoleService().setRoleForTest(UserRole.adminCondominio);
    await tester.pumpWidget(const MaterialApp(home: AdminScreen()));
    for (var i = 0;
        i < 10 && find.text('Seu condomínio').evaluate().isEmpty;
        i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(find.text('Meu condomínio'), findsOneWidget);
    expect(find.text('Seu condomínio'), findsOneWidget);
    expect(find.text('Código de convite: -'), findsOneWidget);
    // Dispose tree cleanly (a tela dispara _load no initState).
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
