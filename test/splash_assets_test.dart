import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:pacoti/screens/splash_screen.dart';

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

  // Task 3 (1.0.38+39): a cena inteira sem corte — fundo + moto dentro
  // de UM MESMO AspectRatio 9/16 (a proporção exata da arte, 1152x2048),
  // centralizado sobre o papelão do Scaffold. Falha antes da task (a
  // splash antiga não tem AspectRatio: o fundo usa BoxFit.cover na tela
  // e a moto é posicionada em relação à tela) e passa depois.
  testWidgets('splash scene fits in one 9:16 box', (tester) async {
    await Supabase.initialize(
      url: 'https://example.supabase.co',
      anonKey: 'test-anon-key',
    );
    await tester.pumpWidget(
      MaterialApp(
        home: const SplashScreen(),
        routes: {
          '/auth': (_) => const Scaffold(body: Text('auth')),
          '/home': (_) => const Scaffold(body: Text('home')),
        },
      ),
    );
    await tester.pump();

    final box = find.byWidgetPredicate(
      (w) => w is AspectRatio && w.aspectRatio == 9 / 16,
    );
    expect(box, findsOneWidget);

    bool isAsset(Image image, String assetName) =>
        image.image is AssetImage &&
        (image.image as AssetImage).assetName == assetName;
    expect(
      find.descendant(
        of: box,
        matching: find.byWidgetPredicate(
          (w) =>
              w is Image &&
              isAsset(w, 'assets/images/splash_fundo_portaria.png'),
        ),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: box,
        matching: find.byWidgetPredicate(
          (w) =>
              w is Image &&
              isAsset(w, 'assets/images/splash_moto.png'),
        ),
      ),
      findsOneWidget,
    );
  });
}
