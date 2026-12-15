// This is a basic Flutter widget test.
//
// To perform an interaction with a widget in your test, use the WidgetTester
// utility in the flutter_test package. For example, you can send tap and scroll
// gestures, verify text matches, and more.

import 'package:flutter_test/flutter_test.dart';

import 'package:pacoti/main.dart';

void main() {
  testWidgets('App loads splash screen', (WidgetTester tester) async {
    await tester.pumpWidget(const PacotiApp());
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('Pacoti'), findsWidgets);
  });
}
