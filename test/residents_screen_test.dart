import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:icons_d2/vadivam.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:pacoti/screens/residents_screen.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  // Task 13 (1.0.36+37): o PIN do morador e os autorizados não
  // existem mais — o menu do cartão só tem Editar e Excluir.
  // Sem Supabase no teste, a lista não carrega (LoadErrorState);
  // o teste garante que nenhum dos dois textos aparece em lugar
  // nenhum da tela. O menu em si vive em resident_card.dart.
  testWidgets('resident card has no pin or authorized menu items',
      (tester) async {
    await tester.pumpWidget(const MaterialApp(home: ResidentsScreen()));
    await tester.pump();
    expect(find.byType(ResidentsScreen), findsOneWidget);
    expect(find.text('PIN de retirada'), findsNothing);
    expect(find.text('Autorizados a retirar'), findsNothing);
    // Dispose tree cleanly (a tela dispara _loadResidents no initState).
    await tester.pumpWidget(const SizedBox.shrink());
  });

  // Task 5 (1.0.39+40): a lupa da busca é prefixIcon — 16, com
  // prefixIconConstraints explícito (36×36), não o padrão 48 do
  // Flutter. O campo renderiza mesmo com a lista em erro, então o
  // teste não depende do Supabase. Mede o tamanho RENDERIZADO
  // (tester.getSize), não só a propriedade size: no aparelho a
  // lupa seguia gigante com size 20 no código, e a causa não foi
  // provada — o teste trava o tamanho real em 16.
  // Falha antes da task (size 20, sem constraints) e passa depois.
  testWidgets('residents search magnifier renders at size 16',
      (tester) async {
    await tester.pumpWidget(const MaterialApp(home: ResidentsScreen()));
    await tester.pump();

    final searchFinder = find.byWidgetPredicate(
      (w) => w is VadivamIcon && w.icon == VadivamIcons.search,
    );
    expect(searchFinder, findsOneWidget);
    expect(tester.widget<VadivamIcon>(searchFinder).size, 16);
    expect(tester.getSize(searchFinder), const Size(16, 16));

    final searchField = find.byWidgetPredicate(
      (w) =>
          w is TextField && w.decoration?.hintText == 'Buscar morador...',
    );
    expect(searchField, findsOneWidget);
    expect(
      tester.widget<TextField>(searchField).decoration?.prefixIconConstraints,
      const BoxConstraints(minWidth: 36, minHeight: 36),
    );
    // Dispose tree cleanly (a tela dispara _loadResidents no initState).
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
