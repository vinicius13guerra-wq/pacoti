import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('new logo loads', (tester) async {
    await tester.pumpWidget(
      MaterialApp(home: SvgPicture.asset('assets/images/logo.svg')),
    );
    expect(find.byType(SvgPicture), findsOneWidget);
  });

  testWidgets('new symbol loads', (tester) async {
    await tester.pumpWidget(
      MaterialApp(home: SvgPicture.asset('assets/images/simbolo.svg')),
    );
    expect(find.byType(SvgPicture), findsOneWidget);
  });

  testWidgets('mono logos load', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Column(
          children: [
            SvgPicture.asset('assets/images/logo_mono_claro.svg'),
            SvgPicture.asset('assets/images/logo_mono_escuro.svg'),
          ],
        ),
      ),
    );
    expect(find.byType(SvgPicture), findsNWidgets(2));
  });
}
