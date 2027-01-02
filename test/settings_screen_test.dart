import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:icons_d2/vadivam.dart';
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

  // Task 4 (1.0.38+39): o ícone do meio do tema é `contrast`
  // (existe no set Vadivam) com tamanho 20 — `sunMoon` a 13px
  // lia como um sol. O leading do ListTile de Tema reflete o
  // modo atual, então com o modo system há dois `contrast` na
  // tela (leading + meio do switch) e nenhum `sunMoon`.
  // Falha antes da task (sunMoon presente, contrast ausente).
  testWidgets('theme switch middle icon is contrast size 20',
      (tester) async {
    final appTheme = await pumpSettings(tester);
    expect(appTheme.themeMode, ThemeMode.system);

    final contrastIcons = tester
        .widgetList<VadivamIcon>(find.byType(VadivamIcon))
        .where((w) => w.icon == VadivamIcons.contrast)
        .toList();
    expect(contrastIcons, hasLength(2));
    for (final icon in contrastIcons) {
      expect(icon.size, 20);
    }
    final sunMoonIcons = tester
        .widgetList<VadivamIcon>(find.byType(VadivamIcon))
        .where((w) => w.icon == VadivamIcons.sunMoon)
        .toList();
    expect(sunMoonIcons, isEmpty);
  });
}
