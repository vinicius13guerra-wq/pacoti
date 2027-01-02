import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_test/flutter_test.dart';

// 1.0.38+39 (Task 5): logo.svg e as versões mono saíram do pubspec —
// nada mais usa esses arquivos (o wordmark virou texto, PacotiWordmark;
// as monos nunca foram usadas em lib/). Os arquivos ficam no repo, mas
// os testes deles saíram junto: asset não declarado falha no teste.
// Só o símbolo continua declarado e testado aqui.
void main() {
  testWidgets('new symbol loads', (tester) async {
    await tester.pumpWidget(
      MaterialApp(home: SvgPicture.asset('assets/images/simbolo.svg')),
    );
    expect(find.byType(SvgPicture), findsOneWidget);
  });
}
