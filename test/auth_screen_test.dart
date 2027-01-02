import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:icons_d2/vadivam.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:pacoti/screens/auth_screen.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  // Task 3 (1.0.38+39): o hero mostra o TOPO da cena (toldo + portaria),
  // não um pedaço do meio: fitWidth com Alignment.topCenter. Antes era
  // BoxFit.cover centralizado, que cortava a imagem numa faixa de 180px.
  testWidgets('login hero is edge to edge', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(home: AuthScreen()),
    );
    await tester.pump();

    final hero = tester.widget<Image>(find.byKey(const Key('login_hero')));
    expect(hero.fit, BoxFit.fitWidth);
    expect(hero.alignment, Alignment.topCenter);
    expect(tester.takeException(), isNull);
  });

  testWidgets('login fits without scrolling', (tester) async {
    // iPhone 14: 390x844 @3x, teclado fechado.
    tester.view.physicalSize = const Size(1170, 2532);
    tester.view.devicePixelRatio = 3.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      const MaterialApp(home: AuthScreen()),
    );
    await tester.pump();

    final viewport = tester.getSize(find.byType(SingleChildScrollView));
    final content = tester.getSize(find.byKey(const Key('login_content')));
    expect(content.height, lessThanOrEqualTo(viewport.height));
  });

  // Task 1 (1.0.38+39): a chave do login é prefixIcon — 20, não o
  // padrão 24 do Vadivam (que lê ~20% maior que o Material).
  // Falha antes da task (size null) e passa depois (size 20).
  testWidgets('login key icons are size 20', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(home: AuthScreen()),
    );
    await tester.pump();

    final keys = tester
        .widgetList<VadivamIcon>(find.byType(VadivamIcon))
        .where((w) => w.icon == VadivamIcons.keyRound)
        .toList();
    // Código do condomínio + senha.
    expect(keys, hasLength(2));
    for (final icon in keys) {
      expect(icon.size, 20);
    }
    await tester.pumpWidget(const SizedBox.shrink());
  });

  // Task 5 (1.0.38+39): o hero do login mostra o wordmark "pacoti" como
  // texto (Roboto), não o logo.svg com wordmark desenhado. Falha antes
  // da task (não há Text('pacoti'); há um SvgPicture com logo.svg).
  testWidgets('login hero shows pacoti wordmark as text', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(home: AuthScreen()),
    );
    await tester.pump();

    expect(find.text('pacoti'), findsOneWidget);
    expect(find.byType(SvgPicture), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
