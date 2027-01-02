import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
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

  // Adendo (1.0.40+41): a lupa da busca é prefixIcon — 16, com
  // prefixIconConstraints explícito (36×36), não o padrão 48 do
  // Flutter, E com o prefixIcon envolvido num Center. O campo
  // renderiza mesmo com a lista em erro, então o teste não depende
  // do Supabase. O teste da 1.0.39+40 media a CAIXA do VadivamIcon
  // (tester.getSize) e afirmava 16×16 — ele FALHARIA se rodado: a
  // caixa retorna 36×36, porque o slot prefixIcon envolve o ícone
  // num ConstrainedBox com o mínimo das constraints e o
  // RenderConstrainedBox prende o SizedBox de 16 PARA CIMA. Este
  // teste mede o GLIFO (o SvgPicture interno do VadivamIcon) e
  // afirma 16×16, e trava a estrutura que garante isso: o Center
  // entre o slot e o ícone, que absorve o mínimo do slot.
  // Falha antes do adendo (sem Center: glifo a 36dp) e passa depois.
  testWidgets('residents search magnifier renders at size 16',
      (tester) async {
    await tester.pumpWidget(const MaterialApp(home: ResidentsScreen()));
    await tester.pump();

    final searchFinder = find.byWidgetPredicate(
      (w) => w is VadivamIcon && w.icon == VadivamIcons.search,
    );
    expect(searchFinder, findsOneWidget);
    expect(tester.widget<VadivamIcon>(searchFinder).size, 16);

    final searchField = find.byWidgetPredicate(
      (w) =>
          w is TextField && w.decoration?.hintText == 'Buscar morador...',
    );
    expect(searchField, findsOneWidget);
    final decoration =
        tester.widget<TextField>(searchField).decoration!;
    // O prefixIcon é um Center que envolve a lupa...
    expect(decoration.prefixIcon, isA<Center>());
    final center = decoration.prefixIcon as Center;
    expect(center.child, isA<VadivamIcon>());
    final icon = center.child as VadivamIcon;
    expect(icon.icon, VadivamIcons.search);
    expect(icon.size, 16);
    // ...e o slot continua 36×36 (agora só define a largura do
    // slot, não o glifo — tirar as constraints voltaria o slot
    // para o padrão 48 e deslocaria o texto do campo).
    expect(
      decoration.prefixIconConstraints,
      const BoxConstraints(minWidth: 36, minHeight: 36),
    );

    // O GLIFO, não a caixa: o SvgPicture interno do VadivamIcon
    // mede 16×16 na tela.
    final glyph = find.descendant(
      of: searchFinder,
      matching: find.byType(SvgPicture),
    );
    expect(glyph, findsOneWidget);
    expect(tester.getSize(glyph), const Size(16, 16));

    // Dispose tree cleanly (a tela dispara _loadResidents no initState).
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
