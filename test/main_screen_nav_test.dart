import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:icons_d2/vadivam.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:pacoti/config/routes.dart';

/// Mesmo stub da home_screen_test: toda leitura do Supabase
/// devolve lista vazia. A nav é montada no primeiro frame — o
/// teste lê os destinos antes de qualquer navegação assíncrona
/// do _checkCondominium (que roda no post-frame e precisa de
/// vários pumps para chegar ao pushReplacement).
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

  // Task 4 (1.0.38+39): a nav tem 4 destinos com ícones distintos
  // — Protocolo é clipboard-list (escolha do painel), não o
  // package-open de Encomendas. Falha antes da task (só 3 ícones
  // distintos, sem clipboard-list) e passa depois.
  testWidgets('nav has four destinations with distinct icons',
      (tester) async {
    await tester.pumpWidget(const MaterialApp(home: MainScreen()));

    final destinations = tester
        .widgetList<NavigationDestination>(find.byType(NavigationDestination))
        .toList();
    expect(destinations, hasLength(4));
    expect(
      destinations.map((d) => d.label).toList(),
      ['Início', 'Protocolo', 'Encomendas', 'Moradores'],
    );
    final icons = <VadivamIconData>{};
    for (final d in destinations) {
      final icon = d.icon as VadivamIcon;
      final selectedIcon = d.selectedIcon as VadivamIcon;
      expect(selectedIcon.icon, icon.icon);
      icons.add(icon.icon);
    }
    expect(icons, hasLength(4));
    expect(
      icons,
      containsAll([
        VadivamIcons.house,
        VadivamIcons.clipboardList,
        VadivamIcons.packageOpen,
        VadivamIcons.usersRound,
      ]),
    );
    // Dispose tree cleanly (a tela dispara _checkCondominium e
    // _loadData no initState).
    await tester.pumpWidget(const SizedBox.shrink());
  });

  // Task 3 (1.0.39+40): o drawer não tem mais o tile "Condomínio
  // logado" — o condomínio aparece dentro de "Meu condomínio"
  // (admin) e na linha "Logado como" da home (porteiro). A árvore
  // do drawer é lida no primeiro frame, antes da navegação
  // assíncrona do _checkCondominium (mesmo padrão do teste da nav).
  // Limite honesto do harness: sem usuário autenticado o
  // _condoName nunca carrega, então este teste prende a ausência
  // do tile na árvore — a remoção em si é verificada por revisão
  // do diff + checklist no telefone.
  testWidgets('drawer has no Condomínio logado tile', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: MainScreen()));
    expect(find.text('Condomínio logado'), findsNothing);
    // Guarda contra apagar demais: os itens fixos continuam lá.
    expect(find.text('Ajustes'), findsOneWidget);
    expect(find.text('Perfil'), findsOneWidget);
    // Dispose tree cleanly (a tela dispara _checkCondominium e
    // _loadData no initState).
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
