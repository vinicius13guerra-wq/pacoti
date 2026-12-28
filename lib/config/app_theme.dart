import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

class AppTheme extends ChangeNotifier {
  static const String _themeKey = 'app_theme_mode';

  ThemeMode _themeMode = ThemeMode.system;

  ThemeMode get themeMode => _themeMode;

  bool get isDark => _themeMode == ThemeMode.dark;

  AppTheme() {
    _loadTheme();
  }

  Future<void> _loadTheme() async {
    final prefs = await SharedPreferences.getInstance();
    final savedMode = prefs.getString(_themeKey);
    if (savedMode == 'dark') {
      _themeMode = ThemeMode.dark;
    } else if (savedMode == 'light') {
      _themeMode = ThemeMode.light;
    } else {
      _themeMode = ThemeMode.system;
    }
    notifyListeners();
  }

  Future<void> setThemeMode(ThemeMode mode) async {
    _themeMode = mode;
    final prefs = await SharedPreferences.getInstance();
    switch (mode) {
      case ThemeMode.dark:
        await prefs.setString(_themeKey, 'dark');
        break;
      case ThemeMode.light:
        await prefs.setString(_themeKey, 'light');
        break;
      case ThemeMode.system:
        await prefs.setString(_themeKey, 'system');
        break;
    }
    notifyListeners();
  }

  Future<void> toggleTheme() async {
    if (_themeMode == ThemeMode.light) {
      await setThemeMode(ThemeMode.dark);
    } else {
      await setThemeMode(ThemeMode.light);
    }
  }
}

class AppColors {
  // Identidade Pacoti 60/30/10 (manual v1.0, 24/12/2026)
  static const Color papelao = Color(0xFFECE5D8);
  static const Color marrom = Color(0xFF4A3122);
  static const Color marrom70 = Color(0xFF6E5B4B);
  static const Color marrom20 = Color(0xFFD8CFC2);
  static const Color marrom10 = Color(0xFFEDE6DB);
  static const Color azul = Color(0xFF2879E4);
  static const Color azulContainer = Color(0xFFDFEBFB);
  static const Color azulOnDark = Color(0xFF6FA8F0);
  // Aliases M3 — mesmos nomes de antes, valores novos
  static const Color primary = azul;
  static const Color primaryContainer = azulContainer;
  static const Color onPrimary = Colors.white;
  static const Color onPrimaryContainer = marrom;
  static const Color secondary = marrom;
  static const Color secondaryContainer = marrom10;
  static const Color background = papelao;
  static const Color surface = papelao;
  static const Color surfaceVariant = marrom10;
  static const Color surfaceContainer = Colors.white;
  static const Color onSurface = marrom;
  static const Color onSurfaceVariant = marrom70;
  static const Color outline = marrom20;
  static const Color outlineVariant = marrom10;
  // Funcionais (do manual)
  static const Color error = Color(0xFFA32829);
  static const Color errorContainer = Color(0xFFFCE8E6);
  static const Color onError = Colors.white;
  static const Color onErrorContainer = error;
  static const Color pending = Color(0xFF86500E);
  static const Color pendingContainer = Color(0xFFFFF0D7);
  // Dark — neutros azul-marinho escuros, não marrons: o tema escuro
  // é o inverso do claro, mas o fundo marrom (#211710) deixava todas
  // as telas com banho de marrom. O marrom fica só como acento
  // (botões/snackbars pontuais); o azul #2879E4 segue o destaque.
  static const Color cardLight = Colors.white;
  static const Color cardDark = Color(0xFF1A2130);
  static const Color scaffoldDark = Color(0xFF10151D);
  static const Color darkText = papelao;
  static const Color darkTextSecondary = Color(0xFF9AA7B8);
  static const Color darkBorder = Color(0xFF2C3648);
  static const Color darkSurface = Color(0xFF1A2130);
  static const Color darkError = Color(0xFFF28B82);
  static const Color darkErrorContainer = Color(0xFF5C1A1A);
  static const Color darkPending = Color(0xFFFFCC80);
  static const Color darkPendingContainer = Color(0xFF3D2A08);

  /// Theme-aware blue for link/accent text: azul (#2879E4) in light,
  /// azulOnDark (#6FA8F0) in dark.
  static Color linkText(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark ? azulOnDark : azul;

  /// Same theme-aware blue as [linkText], for accent uses.
  static Color accent(BuildContext context) => linkText(context);
}

class AppSpacing {
  static const double xs = 4.0;
  static const double sm = 8.0;
  static const double md = 12.0;
  static const double lg = 16.0;
  static const double xl = 24.0;
  static const double xxl = 32.0;
}

/// Texto numérico tabular (item 2): dígitos com largura fixa
/// (figuras tabulares) para contagens que mudam de valor não
/// "dançarem" na tela (ex.: 9 → 10). `FontFeature` está em `dart:ui`,
/// que `material.dart` já reexporta — nenhum import novo.
/// Uso: `AppText.tabular(textTheme.titleLarge)`.
class AppText {
  static const List<FontFeature> tabularFigures = [
    FontFeature.tabularFigures(),
  ];

  /// Aplica figuras tabulares ao estilo base, sem tocar no resto.
  static TextStyle tabular(TextStyle? base) =>
      (base ?? const TextStyle()).copyWith(fontFeatures: tabularFigures);
}

/// Linguagem única dos selos/chips (item 12 / Semelhança): o light e
/// o dark já usavam o mesmo formato (StadiumBorder) e a mesma
/// tipografia de selo selecionado (Roboto 12, w500, branco) — mas
/// cada tema repetia a definição, ou seja, a próxima mudança de
/// estilo divergiria em silêncio. A definição agora é uma só
/// ([selectedLabelStyle]) e os dois `chipTheme`s a referenciam;
/// só fundo/borda/label variam com o tema, como devem. Nenhum
/// estilo visual novo, nenhuma mudança de aparência.
class AppChips {
  static const TextStyle selectedLabelStyle = TextStyle(
    fontFamily: 'Roboto',
    fontSize: 12,
    height: 16 / 12,
    fontWeight: FontWeight.w500,
    letterSpacing: 0.5,
    color: Colors.white,
  );
}

/// Tipografia display (Reel: título gigante, letras mais juntas).
/// Roboto — a mesma família do app, sem fonte nova — peso alto
/// (w800) e tracking apertado (-0.5). Os tamanhos são os de uso:
/// [greeting] para a saudação da Home (32), [appBarTitle] para os
/// títulos das telas (24, cabe na AppBar de 56) e [sectionTitle]
/// para os títulos de seção (22). A cor vem por parâmetro porque
/// varia com o tema; sem cor, herda a cor do texto ambiente.
class AppDisplay {
  static const double _tracking = -0.5;

  static TextStyle greeting({Color? color}) => TextStyle(
        fontFamily: 'Roboto',
        fontSize: 32,
        height: 36 / 32,
        fontWeight: FontWeight.w800,
        letterSpacing: _tracking,
        color: color,
      );

  static TextStyle appBarTitle({Color? color}) => TextStyle(
        fontFamily: 'Roboto',
        fontSize: 24,
        height: 28 / 24,
        fontWeight: FontWeight.w800,
        letterSpacing: _tracking,
        color: color,
      );

  static TextStyle sectionTitle({Color? color}) => TextStyle(
        fontFamily: 'Roboto',
        fontSize: 22,
        height: 28 / 22,
        fontWeight: FontWeight.w800,
        letterSpacing: _tracking,
        color: color,
      );
}

/// Raios de canto (Apple: cantos concêntricos).
/// Quando um retângulo arredondado está dentro de outro com o mesmo
/// centro, o raio interno é o externo menos a distância entre as
/// bordas — [concentric] — para as curvas ficarem paralelas em vez
/// de dois raios iguais ou arbitrários. Elementos flutuantes
/// (botões, campos, chips, selos) não são superfícies aninhadas e
/// mantêm o próprio raio: a regra só vale para a superfície que
/// encosta na borda da externa (gap 0) ou corre paralela a ela.
class AppRadii {
  /// Raio externo dos cards.
  static const double card = 16.0;

  /// Raio externo dos diálogos.
  static const double dialog = 16.0;

  /// Raio do topo das folhas (bottom sheets).
  static const double sheetTop = 16.0;

  /// Raio interno concêntrico: [outerRadius] menos [gap], nunca
  /// abaixo de zero. Com gap 0 (superfície colada na borda da
  /// externa), o raio interno é o mesmo do externo.
  static double concentric(double outerRadius, double gap) {
    final r = outerRadius - gap;
    return r < 0 ? 0 : r;
  }
}

/// Escala tipográfica M3 do manual (Roboto). [textColor] é a cor do texto
/// principal e [secondaryColor] a do texto secundário — marrom/marrom70 no
/// light, #ECE5D8/#B9A98F no dark.
TextTheme _buildTextTheme(Color textColor, Color secondaryColor) {
  TextStyle style({
    required double size,
    required double heightPx,
    required FontWeight weight,
    double letterSpacing = 0,
    Color? color,
  }) =>
      TextStyle(
        fontFamily: 'Roboto',
        fontSize: size,
        height: heightPx / size,
        fontWeight: weight,
        letterSpacing: letterSpacing,
        color: color ?? textColor,
      );

  return TextTheme(
    // Display (Reel): título gigante, letras mais juntas — peso alto e
    // tracking apertado. Só a tela de cadastro usa displayLarge (o
    // código gerado, que fica mais legível em negrito).
    displayLarge: style(
        size: 57, heightPx: 64, weight: FontWeight.w700, letterSpacing: -0.75),
    displayMedium: style(
        size: 45, heightPx: 52, weight: FontWeight.w700, letterSpacing: -0.75),
    displaySmall: style(
        size: 36, heightPx: 44, weight: FontWeight.w700, letterSpacing: -0.75),
    headlineLarge: style(size: 32, heightPx: 40, weight: FontWeight.w400),
    headlineMedium: style(size: 28, heightPx: 36, weight: FontWeight.w400),
    headlineSmall: style(size: 24, heightPx: 32, weight: FontWeight.w400),
    titleLarge: style(size: 22, heightPx: 28, weight: FontWeight.w700),
    titleMedium: style(
        size: 16, heightPx: 24, weight: FontWeight.w700, letterSpacing: 0.1),
    titleSmall: style(
        size: 14, heightPx: 20, weight: FontWeight.w500, letterSpacing: 0.1),
    bodyLarge: style(
        size: 16, heightPx: 24, weight: FontWeight.w400, letterSpacing: 0.5),
    bodyMedium: style(
        size: 14, heightPx: 20, weight: FontWeight.w400, letterSpacing: 0.25),
    bodySmall: style(
        size: 12,
        heightPx: 16,
        weight: FontWeight.w400,
        letterSpacing: 0.4,
        color: secondaryColor),
    labelLarge: style(
        size: 14, heightPx: 20, weight: FontWeight.w700, letterSpacing: 0.1),
    labelMedium: style(
        size: 12,
        heightPx: 16,
        weight: FontWeight.w500,
        letterSpacing: 0.5,
        color: secondaryColor),
    labelSmall: style(
        size: 10,
        heightPx: 16,
        weight: FontWeight.w500,
        color: secondaryColor),
  );
}

/// Token table for the single theme build (F7). The six values that vary
/// between light and dark — background, card, text, secondary text,
/// border, blue text — plus the colour-scheme values that also differ.
/// Light tokens are the old `LightTheme` values, dark tokens the old
/// `DarkTheme` values; no colour, radius, padding or text style changed.
class _ThemeTokens {
  const _ThemeTokens({
    required this.background,
    required this.card,
    required this.text,
    required this.secondaryText,
    required this.border,
    required this.blueText,
    required this.primaryContainer,
    required this.onPrimaryContainer,
    required this.secondary,
    required this.secondaryContainer,
    required this.surfaceContainerHighest,
    required this.error,
    required this.errorContainer,
    required this.onError,
    required this.outlineVariant,
    required this.snackBarBackground,
    required this.outlinedButtonSide,
    required this.navIndicatorAlpha,
    required this.overlayStyle,
  });

  final Color background;
  final Color card;
  final Color text;
  final Color secondaryText;
  final Color border;
  final Color blueText;
  final Color primaryContainer;
  final Color onPrimaryContainer;
  final Color secondary;
  final Color secondaryContainer;
  final Color surfaceContainerHighest;
  final Color error;
  final Color errorContainer;
  final Color onError;
  final Color outlineVariant;
  final Color snackBarBackground;
  final Color outlinedButtonSide;
  final double navIndicatorAlpha;
  final SystemUiOverlayStyle overlayStyle;
}

const _lightTokens = _ThemeTokens(
  background: AppColors.background,
  card: AppColors.cardLight,
  text: AppColors.onSurface,
  secondaryText: AppColors.onSurfaceVariant,
  border: AppColors.outline,
  blueText: AppColors.azul,
  primaryContainer: AppColors.primaryContainer,
  onPrimaryContainer: AppColors.onPrimaryContainer,
  secondary: AppColors.secondary,
  secondaryContainer: AppColors.secondaryContainer,
  surfaceContainerHighest: AppColors.surfaceVariant,
  error: AppColors.error,
  errorContainer: AppColors.errorContainer,
  onError: AppColors.onError,
  outlineVariant: AppColors.outlineVariant,
  snackBarBackground: AppColors.secondary,
  outlinedButtonSide: AppColors.secondary,
  navIndicatorAlpha: 0.10,
  overlayStyle: SystemUiOverlayStyle.dark,
);

const _darkTokens = _ThemeTokens(
  background: AppColors.scaffoldDark,
  card: AppColors.cardDark,
  text: AppColors.darkText,
  secondaryText: AppColors.darkTextSecondary,
  border: AppColors.darkBorder,
  blueText: AppColors.azulOnDark,
  primaryContainer: Color(0xFF1E3A5C),
  onPrimaryContainer: AppColors.primaryContainer,
  secondary: AppColors.darkTextSecondary,
  secondaryContainer: AppColors.darkSurface,
  surfaceContainerHighest: AppColors.darkSurface,
  error: AppColors.darkError,
  errorContainer: AppColors.darkErrorContainer,
  onError: AppColors.scaffoldDark,
  outlineVariant: AppColors.darkSurface,
  snackBarBackground: AppColors.cardDark,
  outlinedButtonSide: AppColors.darkBorder,
  navIndicatorAlpha: 0.20,
  overlayStyle: SystemUiOverlayStyle.light,
);

ThemeData _buildTheme({required bool dark}) {
  final t = dark ? _darkTokens : _lightTokens;

  final colorScheme = dark
      ? ColorScheme.dark(
          primary: AppColors.primary,
          onPrimary: AppColors.onPrimary,
          primaryContainer: t.primaryContainer,
          onPrimaryContainer: t.onPrimaryContainer,
          secondary: t.secondary,
          secondaryContainer: t.secondaryContainer,
          surface: t.background,
          onSurface: t.text,
          surfaceContainerHighest: t.surfaceContainerHighest,
          error: t.error,
          errorContainer: t.errorContainer,
          onError: t.onError,
          outline: t.border,
          outlineVariant: t.outlineVariant,
        )
      : ColorScheme.light(
          primary: AppColors.primary,
          onPrimary: AppColors.onPrimary,
          primaryContainer: t.primaryContainer,
          onPrimaryContainer: t.onPrimaryContainer,
          secondary: t.secondary,
          secondaryContainer: t.secondaryContainer,
          surface: t.background,
          onSurface: t.text,
          surfaceContainerHighest: t.surfaceContainerHighest,
          error: t.error,
          errorContainer: t.errorContainer,
          onError: t.onError,
          outline: t.border,
          outlineVariant: t.outlineVariant,
        );

  final textTheme = _buildTextTheme(t.text, t.secondaryText);

  return ThemeData(
    useMaterial3: true,
    fontFamily: 'Roboto',
    colorScheme: colorScheme,
    textTheme: textTheme,
    scaffoldBackgroundColor: t.background,
    appBarTheme: AppBarTheme(
      centerTitle: true,
      elevation: 0,
      backgroundColor: t.background,
      foregroundColor: t.text,
      systemOverlayStyle: t.overlayStyle,
      titleTextStyle: AppDisplay.appBarTitle(color: t.text),
    ),
    cardTheme: CardThemeData(
      elevation: 0,
      color: t.card,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadii.card),
        side: BorderSide(color: t.border, width: 0.5),
      ),
      margin: const EdgeInsets.symmetric(
          horizontal: AppSpacing.lg, vertical: AppSpacing.sm),
    ),
    elevatedButtonTheme: ElevatedButtonThemeData(
      style: ElevatedButton.styleFrom(
        backgroundColor: AppColors.primary,
        foregroundColor: AppColors.onPrimary,
        elevation: 0,
        minimumSize: const Size(0, 48),
        padding: const EdgeInsets.symmetric(horizontal: 24),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(13),
        ),
        textStyle: const TextStyle(
          fontFamily: 'Roboto',
          fontSize: 14,
          height: 20 / 14,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.1,
          color: Colors.white,
        ),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: AppColors.primary,
        foregroundColor: AppColors.onPrimary,
        elevation: 0,
        minimumSize: const Size(0, 48),
        padding: const EdgeInsets.symmetric(horizontal: 24),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(13),
        ),
        textStyle: const TextStyle(
          fontFamily: 'Roboto',
          fontSize: 14,
          height: 20 / 14,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.1,
          color: Colors.white,
        ),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        backgroundColor: t.card,
        foregroundColor: t.text,
        elevation: 0,
        minimumSize: const Size(0, 48),
        padding: const EdgeInsets.symmetric(horizontal: 24),
        side: BorderSide(color: t.outlinedButtonSide, width: 1),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(13),
        ),
        textStyle: TextStyle(
          fontFamily: 'Roboto',
          fontSize: 14,
          height: 20 / 14,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.1,
          color: t.text,
        ),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: t.blueText,
        textStyle: TextStyle(
          fontFamily: 'Roboto',
          fontSize: 14,
          height: 20 / 14,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.1,
          color: t.blueText,
        ),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: t.card,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(13),
        borderSide: BorderSide(color: t.border, width: 1),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(13),
        borderSide: BorderSide(color: t.border, width: 1),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(13),
        borderSide: const BorderSide(color: AppColors.primary, width: 2),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(13),
        borderSide: BorderSide(color: t.error, width: 1),
      ),
      focusedErrorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(13),
        borderSide: BorderSide(color: t.error, width: 2),
      ),
      contentPadding:
          const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      labelStyle: TextStyle(
        fontFamily: 'Roboto',
        color: t.secondaryText,
        fontSize: 14,
        fontWeight: FontWeight.w400,
      ),
      hintStyle: TextStyle(
        fontFamily: 'Roboto',
        color: t.secondaryText,
        fontSize: 14,
        fontWeight: FontWeight.w400,
      ),
      floatingLabelStyle: TextStyle(
        fontFamily: 'Roboto',
        color: t.blueText,
        fontSize: 14,
        fontWeight: FontWeight.w400,
      ),
    ),
    chipTheme: ChipThemeData(
      backgroundColor: t.card,
      disabledColor: t.secondaryContainer,
      selectedColor: AppColors.primary,
      secondarySelectedColor: AppColors.primary,
      checkmarkColor: Colors.white,
      shape: StadiumBorder(
        side: BorderSide(color: t.border),
      ),
      side: BorderSide(color: t.border),
      labelStyle: TextStyle(
        fontFamily: 'Roboto',
        fontSize: 12,
        height: 16 / 12,
        fontWeight: FontWeight.w500,
        letterSpacing: 0.5,
        color: t.text,
      ),
      secondaryLabelStyle: AppChips.selectedLabelStyle,
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: t.card,
      elevation: 0,
      indicatorColor: AppColors.primary.withValues(alpha: t.navIndicatorAlpha),
      labelTextStyle: WidgetStateProperty.resolveWith((states) {
        if (states.contains(WidgetState.selected)) {
          return TextStyle(
            fontFamily: 'Roboto',
            fontSize: 12,
            fontWeight: FontWeight.w700,
            color: t.blueText,
          );
        }
        return TextStyle(
          fontFamily: 'Roboto',
          fontSize: 12,
          fontWeight: FontWeight.w500,
          color: t.secondaryText,
        );
      }),
      iconTheme: WidgetStateProperty.resolveWith((states) {
        if (states.contains(WidgetState.selected)) {
          return IconThemeData(color: t.blueText, size: 24);
        }
        return IconThemeData(color: t.secondaryText, size: 22);
      }),
    ),
    bottomNavigationBarTheme: BottomNavigationBarThemeData(
      backgroundColor: t.card,
      elevation: 0,
      selectedItemColor: t.blueText,
      unselectedItemColor: t.secondaryText,
      selectedLabelStyle: const TextStyle(
        fontFamily: 'Roboto',
        fontSize: 12,
        fontWeight: FontWeight.w700,
      ),
      unselectedLabelStyle: const TextStyle(
        fontFamily: 'Roboto',
        fontSize: 12,
        fontWeight: FontWeight.w500,
      ),
      type: BottomNavigationBarType.fixed,
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: t.card,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadii.dialog),
      ),
      titleTextStyle: textTheme.titleLarge?.copyWith(
        color: t.text,
      ),
      contentTextStyle: textTheme.bodyMedium?.copyWith(
        color: t.text,
      ),
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: t.card,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(AppRadii.sheetTop)),
      ),
    ),
    dividerTheme: DividerThemeData(
      color: t.border,
      thickness: 1,
    ),
    switchTheme: SwitchThemeData(
      trackColor: WidgetStateProperty.resolveWith((states) {
        if (states.contains(WidgetState.selected)) {
          return AppColors.primary;
        }
        return t.border;
      }),
      thumbColor: const WidgetStatePropertyAll(Colors.white),
    ),
    checkboxTheme: CheckboxThemeData(
      fillColor: WidgetStateProperty.resolveWith((states) {
        if (states.contains(WidgetState.selected)) {
          return AppColors.primary;
        }
        return null;
      }),
      checkColor: const WidgetStatePropertyAll(Colors.white),
      side: BorderSide(color: t.border),
    ),
    radioTheme: RadioThemeData(
      fillColor: WidgetStateProperty.resolveWith((states) {
        if (states.contains(WidgetState.selected)) {
          return AppColors.primary;
        }
        return t.secondaryText;
      }),
    ),
    segmentedButtonTheme: SegmentedButtonThemeData(
      style: ButtonStyle(
        backgroundColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return AppColors.primary;
          }
          return t.card;
        }),
        foregroundColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return Colors.white;
          }
          return t.text;
        }),
        side: WidgetStatePropertyAll(
          BorderSide(color: t.border),
        ),
        shape: WidgetStatePropertyAll(
          RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(13),
          ),
        ),
      ),
    ),
    floatingActionButtonTheme: const FloatingActionButtonThemeData(
      backgroundColor: AppColors.primary,
      foregroundColor: Colors.white,
    ),
    snackBarTheme: SnackBarThemeData(
      backgroundColor: t.snackBarBackground,
      contentTextStyle: const TextStyle(
        fontFamily: 'Roboto',
        color: AppColors.background,
      ),
      actionTextColor: AppColors.azulOnDark,
    ),
    progressIndicatorTheme:
        const ProgressIndicatorThemeData(color: AppColors.primary),
    tabBarTheme: TabBarThemeData(
      labelColor: t.text,
      unselectedLabelColor: t.secondaryText,
      indicatorColor: AppColors.primary,
      labelStyle: textTheme.labelLarge,
      unselectedLabelStyle: textTheme.labelLarge,
    ),
    searchBarTheme: SearchBarThemeData(
      backgroundColor: WidgetStatePropertyAll(t.card),
      elevation: const WidgetStatePropertyAll(0),
      hintStyle: WidgetStatePropertyAll(
        TextStyle(
          fontFamily: 'Roboto',
          color: t.secondaryText,
        ),
      ),
      textStyle: WidgetStatePropertyAll(
        TextStyle(
          fontFamily: 'Roboto',
          color: t.text,
        ),
      ),
      shape: WidgetStatePropertyAll(
        RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(13),
          side: BorderSide(color: t.border),
        ),
      ),
    ),
    listTileTheme: ListTileThemeData(
      textColor: t.text,
      iconColor: t.secondaryText,
    ),
    iconTheme: IconThemeData(color: t.secondaryText),
  );
}

class LightTheme {
  static ThemeData get theme => _buildTheme(dark: false);
}

class DarkTheme {
  static ThemeData get theme => _buildTheme(dark: true);
}
