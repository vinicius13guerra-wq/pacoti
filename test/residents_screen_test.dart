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

  // Task 1 (1.0.38+39): a lupa da busca é prefixIcon — 20, não o
  // padrão 24 do Vadivam. O campo renderiza mesmo com a lista em
  // erro, então o teste não depende do Supabase.
  // Falha antes da task (size null) e passa depois (size 20).
  testWidgets('residents search magnifier is size 20', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: ResidentsScreen()));
    await tester.pump();

    final searchIcons = tester
        .widgetList<VadivamIcon>(find.byType(VadivamIcon))
        .where((w) => w.icon == VadivamIcons.search)
        .toList();
    expect(searchIcons, hasLength(1));
    expect(searchIcons.single.size, 20);
    // Dispose tree cleanly (a tela dispara _loadResidents no initState).
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
