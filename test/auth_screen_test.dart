import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:pacoti/screens/auth_screen.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets('login hero is edge to edge', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(home: AuthScreen()),
    );
    await tester.pump();

    final hero = tester.widget<Image>(find.byKey(const Key('login_hero')));
    expect(hero.fit, BoxFit.cover);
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
}
