import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('splash layers load', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Column(
          children: [
            Image.asset('assets/images/splash_fundo_portaria.png'),
            Image.asset('assets/images/splash_moto.png'),
          ],
        ),
      ),
    );
    expect(find.byType(Image), findsNWidgets(2));
  });
}
