import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:pacoti/config/app_theme.dart';

// Fiação do _buildTheme na paleta Marinho & lima (lote 1.0.40+41,
// Task 5). Afirma que cada slot que lia azul/marrom ou branco fixo
// agora lê os tokens novos — nos DOIS temas.
// A armadilha: AppChips.selectedLabelStyle é static const com cor
// branca; os hexes novos são const, então a troca para marinho
// mantém o const (este arquivo trava isso: se alguém voltar a
// const com branco, o teste do chip falha).
void main() {
  group('fiação do tema — Marinho & lima', () {
    test('colorScheme: primary lima + onPrimary marinho nos dois temas',
        () {
      for (final theme in [LightTheme.theme, DarkTheme.theme]) {
        expect(theme.colorScheme.primary, AppColors.lima);
        expect(theme.colorScheme.onPrimary, AppColors.marinho);
      }
    });

    test('botão preenchido: fundo lima + texto marinho nos dois temas',
        () {
      for (final theme in [LightTheme.theme, DarkTheme.theme]) {
        final elevated = theme.elevatedButtonTheme.style;
        expect(elevated?.backgroundColor?.resolve({}), AppColors.lima);
        expect(elevated?.foregroundColor?.resolve({}),
            AppColors.marinho);
        expect(elevated?.textStyle?.resolve({})?.color,
            AppColors.marinho);
        final filled = theme.filledButtonTheme.style;
        expect(filled?.backgroundColor?.resolve({}), AppColors.lima);
        expect(
            filled?.foregroundColor?.resolve({}), AppColors.marinho);
        expect(filled?.textStyle?.resolve({})?.color,
            AppColors.marinho);
      }
    });

    test('botão preenchido renderiza com fundo lima + texto marinho',
        (tester) async {
      for (final theme in [LightTheme.theme, DarkTheme.theme]) {
        await tester.pumpWidget(
          MaterialApp(
            theme: theme,
            home: Scaffold(
              body: ElevatedButton(
                onPressed: () {},
                child: const Text('Registrar'),
              ),
            ),
          ),
        );
        await tester.pump();
        final context = tester.element(find.byType(ElevatedButton));
        final style = Theme.of(context).elevatedButtonTheme.style;
        expect(style?.backgroundColor?.resolve({}), AppColors.lima);
        expect(style?.foregroundColor?.resolve({}), AppColors.marinho);
      }
    });

    test('chip selecionado: fundo lima + label marinho (const mantido)',
        () {
      // A armadilha: selectedLabelStyle continua static const —
      // só a cor trocou (branco -> marinho).
      expect(AppChips.selectedLabelStyle.color, AppColors.marinho);
      for (final theme in [LightTheme.theme, DarkTheme.theme]) {
        expect(theme.chipTheme.selectedColor, AppColors.lima);
        expect(theme.chipTheme.secondarySelectedColor, AppColors.lima);
        expect(theme.chipTheme.secondaryLabelStyle?.color,
            AppColors.marinho);
        expect(theme.chipTheme.checkmarkColor, AppColors.marinho);
      }
    });

    test('chip selecionado renderiza com label marinho', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: LightTheme.theme,
          home: Scaffold(
            body: ChoiceChip(
              label: const Text('Filtro'),
              selected: true,
              onSelected: (_) {},
            ),
          ),
        ),
      );
      await tester.pump();
      final context = tester.element(find.byType(ChoiceChip));
      expect(Theme.of(context).chipTheme.secondaryLabelStyle?.color,
          AppColors.marinho);
    });

    test('snackbar: fundo marinho/marinhoCard + texto marfim + ação lima',
        () {
      final light = LightTheme.theme.snackBarTheme;
      expect(light.backgroundColor, AppColors.marinho);
      expect(light.contentTextStyle?.color, AppColors.marfim);
      expect(light.actionTextColor, AppColors.lima);
      final dark = DarkTheme.theme.snackBarTheme;
      expect(dark.backgroundColor, AppColors.marinhoCard);
      expect(dark.contentTextStyle?.color, AppColors.marfim);
      expect(dark.actionTextColor, AppColors.lima);
    });

    test('checkbox: fill lima + check marinho; switch: thumb marinho '
        'quando selecionado', () {
      for (final theme in [LightTheme.theme, DarkTheme.theme]) {
        expect(
          theme.checkboxTheme.fillColor
              ?.resolve({WidgetState.selected}),
          AppColors.lima,
        );
        expect(
          theme.checkboxTheme.checkColor
              ?.resolve({WidgetState.selected}),
          AppColors.marinho,
        );
        expect(
          theme.switchTheme.trackColor
              ?.resolve({WidgetState.selected}),
          AppColors.lima,
        );
        expect(
          theme.switchTheme.thumbColor
              ?.resolve({WidgetState.selected}),
          AppColors.marinho,
        );
      }
    });

    test('segmentedButton selecionado: lima + foreground marinho', () {
      for (final theme in [LightTheme.theme, DarkTheme.theme]) {
        final style = theme.segmentedButtonTheme.style;
        expect(style?.backgroundColor?.resolve({WidgetState.selected}),
            AppColors.lima);
        expect(style?.foregroundColor?.resolve({WidgetState.selected}),
            AppColors.marinho);
      }
    });

    test('FAB: lima + marinho; progress/tab: lima', () {
      for (final theme in [LightTheme.theme, DarkTheme.theme]) {
        expect(theme.floatingActionButtonTheme.backgroundColor,
            AppColors.lima);
        expect(theme.floatingActionButtonTheme.foregroundColor,
            AppColors.marinho);
        expect(theme.progressIndicatorTheme.color, AppColors.lima);
        expect(theme.tabBarTheme.indicatorColor, AppColors.lima);
      }
    });

    test('textButton e navegação usam o accent (limaTexto/lima)', () {
      expect(
        LightTheme.theme.textButtonTheme.style?.foregroundColor
            ?.resolve({}),
        AppColors.limaTexto,
      );
      expect(
        DarkTheme.theme.textButtonTheme.style?.foregroundColor
            ?.resolve({}),
        AppColors.lima,
      );
      expect(
        LightTheme.theme.navigationBarTheme.iconTheme
            ?.resolve({WidgetState.selected})
            ?.color,
        AppColors.limaTexto,
      );
      expect(
        DarkTheme.theme.navigationBarTheme.iconTheme
            ?.resolve({WidgetState.selected})
            ?.color,
        AppColors.lima,
      );
    });
  });
}
