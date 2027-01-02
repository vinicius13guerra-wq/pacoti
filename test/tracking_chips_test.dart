import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:pacoti/screens/tracking_screen.dart';

/// Stub: lista vazia para tudo — os chips renderizam com contagem 0
/// mesmo sem pacotes, então o teste não depende de dados.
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
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    await Supabase.initialize(
      url: 'https://test.supabase.co',
      publishableKey: 'test-publishable-key',
      httpClient: _EmptyHttpClient(),
    );
  });

  Future<void> _pumpTracking(WidgetTester tester) async {
    // Largura de celular: é nela que o último chip ficava cortado.
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(const MaterialApp(home: TrackingScreen()));
    await tester.pump();
  }

  bool _isHorizontalScroll(Widget w) =>
      w is SingleChildScrollView && w.scrollDirection == Axis.horizontal;

  // Task 9 (1.0.38+39): as duas linhas de chips eram
  // SingleChildScrollView horizontal — o último chip visível ficava
  // cortado no meio da rolagem. Viraram Wrap: todos visíveis sem
  // rolar. Falha antes da task (chips dentro de scroll horizontal,
  // 0 Wrap) e passa depois.
  testWidgets('chips de status e de aviso renderizam em Wrap, sem corte',
      (tester) async {
    await _pumpTracking(tester);

    expect(find.text('Todas (0)'), findsOneWidget);
    expect(find.text('Pendentes (0)'), findsOneWidget);
    expect(find.text('Entregues (0)'), findsOneWidget);
    expect(find.text('Contestadas (0)'), findsOneWidget);

    // A linha de aviso fica atrás do ExpansionTile: expande para
    // conferir os chips dela também.
    await tester.tap(find.text('Aviso: Todos (0)'));
    await tester.pump();

    expect(find.text('Todos (0)'), findsOneWidget);
    expect(find.text('Não avisadas (0)'), findsOneWidget);
    expect(find.text('Avisadas (0)'), findsOneWidget);

    // As duas linhas são Wrap — nenhum chip está mais dentro de
    // scroll horizontal.
    expect(
      find.ancestor(
        of: find.text('Todas (0)'),
        matching: find.byType(Wrap),
      ),
      findsWidgets,
    );
    expect(
      find.ancestor(
        of: find.text('Não avisadas (0)'),
        matching: find.byType(Wrap),
      ),
      findsWidgets,
    );
    expect(
      find.ancestor(
        of: find.text('Todas (0)'),
        matching: find.byWidgetPredicate(_isHorizontalScroll),
      ),
      findsNothing,
    );
    expect(
      find.ancestor(
        of: find.text('Não avisadas (0)'),
        matching: find.byWidgetPredicate(_isHorizontalScroll),
      ),
      findsNothing,
    );
    expect(tester.takeException(), isNull);
  });
}
