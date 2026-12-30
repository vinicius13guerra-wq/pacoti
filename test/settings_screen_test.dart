import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:pacoti/config/app_theme.dart';
import 'package:pacoti/screens/settings_screen.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  Future<AppTheme> pumpSettings(WidgetTester tester) async {
    final appTheme = AppTheme();
    await tester.pumpWidget(
      ChangeNotifierProvider<AppTheme>.value(
        value: appTheme,
        child: const MaterialApp(home: SettingsScreen()),
      ),
    );
    await tester.pump();
    return appTheme;
  }

  testWidgets('theme switch has three positions', (tester) async {
    await pumpSettings(tester);

    expect(find.text('Claro'), findsOneWidget);
    expect(find.text('Automático'), findsOneWidget);
    expect(find.text('Escuro'), findsOneWidget);
    expect(find.text('Sistema'), findsNothing);
    expect(find.byKey(const ValueKey('theme_switch')), findsOneWidget);
  });

  testWidgets('tapping Escuro switches theme to dark', (tester) async {
    final appTheme = await pumpSettings(tester);

    await tester.tap(find.text('Escuro'));
    await tester.pumpAndSettle();

    expect(appTheme.themeMode, ThemeMode.dark);
  });

  testWidgets('tapping Claro switches theme to light', (tester) async {
    final appTheme = await pumpSettings(tester);

    await tester.tap(find.text('Claro'));
    await tester.pumpAndSettle();

    expect(appTheme.themeMode, ThemeMode.light);
  });

  testWidgets('tapping Automático switches theme to system', (tester) async {
    final appTheme = await pumpSettings(tester);

    await tester.tap(find.text('Escuro'));
    await tester.pumpAndSettle();
    expect(appTheme.themeMode, ThemeMode.dark);

    await tester.tap(find.text('Automático'));
    await tester.pumpAndSettle();

    expect(appTheme.themeMode, ThemeMode.system);
  });

  testWidgets('dragging the thumb right switches theme to dark',
      (tester) async {
    final appTheme = await pumpSettings(tester);
    expect(appTheme.themeMode, ThemeMode.system);

    await tester.drag(
      find.byKey(const ValueKey('theme_switch')),
      const Offset(300, 0),
    );
    await tester.pumpAndSettle();

    expect(appTheme.themeMode, ThemeMode.dark);
  });

  testWidgets('settings screen has no Material icons', (tester) async {
    await pumpSettings(tester);

    expect(find.byType(Icon), findsNothing);
  });
}
