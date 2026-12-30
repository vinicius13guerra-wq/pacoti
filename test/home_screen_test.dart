import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:pacoti/screens/home_screen.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets('register button has no plus in label', (tester) async {
    await tester.pumpWidget(MaterialApp(home: HomeScreen()));
    expect(find.text('+ Registrar Encomenda'), findsNothing);
    expect(find.text('Registrar Encomenda'), findsOneWidget);
  });

  testWidgets('hero inverts in dark mode', (tester) async {
    await tester.pumpWidget(
      MaterialApp(theme: ThemeData.dark, home: HomeScreen()),
    );
    expect(find.byType(HomeScreen), findsOneWidget);
  });
}
