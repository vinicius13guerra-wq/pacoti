import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:icons_d2/vadivam.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:pacoti/config/app_theme.dart';
import 'package:pacoti/screens/home_screen.dart';

/// HTTP stub: toda leitura do Supabase devolve lista vazia, para a
/// Home carregar o branch com dados (stats zerados) sem backend.
/// Sem ele, `_loadData` cai no LoadErrorState e os stat cards nunca
/// renderizam. A Task 1 só precisa dos cards na árvore para medir
/// o ícone — nenhum comportamento de rede é testado aqui.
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

  // Supabase precisa estar inicializado antes da Home bombear:
  // `Supabase.instance.client` sem init joga StateError e a tela
  // cai no erro. O mock de SharedPreferences vem antes do init,
  // porque o storage do auth usa SharedPreferences.
  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    await Supabase.initialize(
      url: 'https://test.supabase.co',
      publishableKey: 'test-publishable-key',
      httpClient: _EmptySupabaseHttpClient(),
    );
  });

  testWidgets('register button has no plus in label', (tester) async {
    await tester.pumpWidget(MaterialApp(home: HomeScreen()));
    expect(find.text('+ Registrar Encomenda'), findsNothing);
    expect(find.text('Registrar Encomenda'), findsOneWidget);
  });

  // Task 6 (1.0.38+39): a inversão do hero no escuro (Task 4 do
  // lote 1.0.36+37) foi revertida — o hero é marrom com texto
  // papelão nos dois temas, contínuo com a AppBar marrom. O teste
  // procura o Container do hero pelo fundo marrom: antes da task
  // o escuro tinha marrom10 e o teste falhava (nenhum marrom).
  testWidgets('hero stays marrom in dark mode', (tester) async {
    for (final theme in [ThemeData.light(), ThemeData.dark()]) {
      await tester.pumpWidget(MaterialApp(theme: theme, home: HomeScreen()));
      for (var i = 0;
          i < 10 && find.text('Registrar Encomenda').evaluate().isEmpty;
          i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(find.text('Registrar Encomenda'), findsOneWidget);

      final heroContainers = tester.widgetList<Container>(
        find.byWidgetPredicate(
          (w) =>
              w is Container &&
              w.decoration is BoxDecoration &&
              (w.decoration as BoxDecoration).color == AppColors.marrom,
        ),
      );
      expect(heroContainers, hasLength(1));
      await tester.pumpWidget(const SizedBox.shrink());
    }
  });

  // Task 1 (1.0.38+39): os cards de estatística da home têm ícone
  // 18 (22 × 0,83), não 22. Com dados vazios o branch carregado
  // renderiza os 3 cards (Pendentes/Entregues/Moradores) e nenhum
  // outro `package`/`badgeCheck`/`usersRound` — o filtro abaixo pega
  // só os stat cards.
  // Task 4 (1.0.38+39): o card Moradores usa `usersRound`
  // (escolha do painel), não `users` — o filtro inclui usersRound
  // e o teste afirma o conjunto exato dos 3 ícones.
  // Task 4 (1.0.39+40): sem o quadrado colorido atrás, o ícone
  // respira e sobe de 18 para 20.
  // Falha antes da task (size 18) e passa depois (size 20).
  testWidgets('stat card icons are size 20', (tester) async {
    await tester.pumpWidget(MaterialApp(home: HomeScreen()));
    // Espera o branch carregado: o botão do hero só existe nele
    // (antes disso é skeleton, depois LoadErrorState).
    for (var i = 0;
        i < 10 && find.text('Registrar Encomenda').evaluate().isEmpty;
        i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(find.text('Registrar Encomenda'), findsOneWidget);

    final statIcons = tester
        .widgetList<VadivamIcon>(find.byType(VadivamIcon))
        .where((w) =>
            w.icon == VadivamIcons.package ||
            w.icon == VadivamIcons.badgeCheck ||
            w.icon == VadivamIcons.usersRound)
        .toList();
    expect(statIcons, hasLength(3));
    expect(
      statIcons.map((w) => w.icon).toSet(),
      {
        VadivamIcons.package,
        VadivamIcons.badgeCheck,
        VadivamIcons.usersRound,
      },
    );
    for (final icon in statIcons) {
      expect(icon.size, 20);
    }
    // Dispose tree cleanly (a tela dispara _loadData no initState).
    await tester.pumpWidget(const SizedBox.shrink());
  });

  // Task 4 (1.0.39+40): os cards da home não têm quadrado
  // colorido atrás do ícone — o Container 42×42 com fundo
  // `color.withValues(alpha: 0.12)` foi removido do _StatCard.
  // Falha antes da task (3 Containers 42×42, um por card) e passa
  // depois (nenhum). O 42×42 só existia no _StatCard.
  testWidgets('stat card icons have no colored square behind them',
      (tester) async {
    await tester.pumpWidget(MaterialApp(home: HomeScreen()));
    // Espera o branch carregado: o botão do hero só existe nele.
    for (var i = 0;
        i < 10 && find.text('Registrar Encomenda').evaluate().isEmpty;
        i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(find.text('Registrar Encomenda'), findsOneWidget);

    final squares = tester.widgetList<Container>(
      find.byWidgetPredicate(
        (w) =>
            w is Container &&
            w.constraints?.maxWidth == 42 &&
            w.constraints?.maxHeight == 42,
      ),
    );
    expect(squares, isEmpty);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  // Task 3 (1.0.39+40): a linha "Logado como" inclui o condomínio
  // para o porteiro, que não abre a tela de admin: "Logado como
  // Eduardo · Ideale Premium". Sem condomínio, só o nome.
  // Falha antes da task (o helper não existe) e passa depois.
  test('loggedInAsLine includes condo name when present', () {
    expect(
      loggedInAsLine('Eduardo', 'Ideale Premium'),
      'Logado como Eduardo · Ideale Premium',
    );
    expect(loggedInAsLine('Eduardo', null), 'Logado como Eduardo');
    expect(loggedInAsLine('Eduardo', '   '), 'Logado como Eduardo');
  });
}
