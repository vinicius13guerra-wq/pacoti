import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:pacoti/screens/splash_screen.dart';

Widget _splashApp() {
  return MaterialApp(
    home: const SplashScreen(),
    routes: {
      '/auth': (_) => const Scaffold(body: Text('auth')),
      '/home': (_) => const Scaffold(body: Text('home')),
    },
  );
}

void main() {
  setUpAll(() async {
    // Sem sessão: currentUser é null e a splash resolve para /auth.
    await Supabase.initialize(
      url: 'https://example.supabase.co',
      anonKey: 'test-anon-key',
    );
  });

  testWidgets('tap skips splash animation', (tester) async {
    await tester.pumpWidget(_splashApp());
    await tester.pump();
    expect(find.byType(SplashScreen), findsOneWidget);

    await tester.tap(find.byType(SplashScreen));
    await tester.pumpAndSettle();

    expect(find.byType(SplashScreen), findsNothing);
    expect(find.text('auth'), findsOneWidget);
  });

  testWidgets('splash navigates to auth when animation ends',
      (tester) async {
    await tester.pumpWidget(_splashApp());
    await tester.pumpAndSettle(const Duration(seconds: 2));

    expect(find.byType(SplashScreen), findsNothing);
    expect(find.text('auth'), findsOneWidget);
  });
}
