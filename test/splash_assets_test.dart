import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:pacoti/screens/splash_screen.dart';

void main() {
  // Inicializa uma vez para todos os testes do arquivo (o segundo
  // initialize no mesmo processo falha).
  setUpAll(() async {
    await Supabase.initialize(
      url: 'https://example.supabase.co',
      anonKey: 'test-anon-key',
    );
  });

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

  // Task 2 (1.0.39+40, item 2c): a cena inteira sem corte — fundo +
  // moto dentro de UMA MESMA caixa 9/16 (a proporção exata da arte,
  // 1152x2048), dimensionada pela dimensão limitante e centralizada:
  // largura = min(largura da tela, altura da tela × 9/16). O
  // AspectRatio(9/16) do lote 1.0.38+39 deveria fazer isso, mas no
  // aparelho a cena ainda cortava; agora o tamanho é explícito.
  // Falha antes da task (a splash antiga usa AspectRatio, sem
  // SizedBox com a largura calculada) e passa depois.
  testWidgets('splash scene fits in one 9:16 box', (tester) async {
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

    final box = find.byKey(const Key('splash_scene_box'));
    expect(box, findsOneWidget);

    // Superfície padrão do teste (800x600): a ALTURA limita —
    // largura = 600 × 9/16 = 337.5, altura = 600.
    expect(tester.getSize(box), const Size(337.5, 600));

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
          (w) => w is Image && isAsset(w, 'assets/images/splash_moto.png'),
        ),
      ),
      findsOneWidget,
    );

    // Tela de celular alta (390x844 lógicos): a LARGURA limita —
    // largura = 390, altura = 390 × 16/9 ≈ 693.3.
    tester.view.physicalSize = const Size(1170, 2532);
    tester.view.devicePixelRatio = 3.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pump();
    final phoneSize = tester.getSize(box);
    expect(phoneSize.width, 390);
    expect(phoneSize.height, moreOrLessEquals(693.33, epsilon: 0.01));
  });

  // Task 2 (1.0.39+40, item 2b): tempo mínimo de exibição de ~3 s —
  // animação de 1,2 s + ~1,8 s segurando a cena final — antes de
  // navegar. Falha antes da task (a splash antiga navega assim que
  // animação + sessão resolvem, ~1,2 s) e passa depois.
  testWidgets('splash holds the final scene ~3s before navigating', (
    tester,
  ) async {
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

    // Animação (1,2 s) terminou, mas o hold (~1,8 s) ainda não:
    // com 2,2 s no total, ainda está na splash.
    await tester.pump(const Duration(milliseconds: 1200));
    await tester.pump(const Duration(milliseconds: 1000));
    expect(find.byType(SplashScreen), findsOneWidget);
    expect(find.text('auth'), findsNothing);

    // Aos ~3,1 s (animação + hold) navega para o login (sem usuário).
    await tester.pump(const Duration(milliseconds: 900));
    await tester.pump();
    expect(find.text('auth'), findsOneWidget);
  });

  // O toque continua pulando direto: cancela a animação e o hold e
  // navega assim que a sessão resolver, sem esperar os ~3 s.
  testWidgets('splash tap skips the hold', (tester) async {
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

    await tester.tap(find.byType(SplashScreen));
    await tester.pump();
    expect(find.text('auth'), findsOneWidget);
  });
}
