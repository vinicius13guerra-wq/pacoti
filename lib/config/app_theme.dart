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

class LightTheme {
  static ThemeData get theme {
    final colorScheme = ColorScheme.light(
      primary: AppColors.primary,
      onPrimary: AppColors.onPrimary,
      primaryContainer: AppColors.primaryContainer,
      onPrimaryContainer: AppColors.onPrimaryContainer,
      secondary: AppColors.secondary,
      secondaryContainer: AppColors.secondaryContainer,
      surface: AppColors.surface,
      onSurface: AppColors.onSurface,
      surfaceContainerHighest: AppColors.surfaceVariant,
      error: AppColors.error,
      errorContainer: AppColors.errorContainer,
      onError: AppColors.onError,
      outline: AppColors.outline,
      outlineVariant: AppColors.outlineVariant,
    );

    final textTheme =
        _buildTextTheme(AppColors.onSurface, AppColors.onSurfaceVariant);

    return ThemeData(
      useMaterial3: true,
      fontFamily: 'Roboto',
      colorScheme: colorScheme,
      textTheme: textTheme,
      scaffoldBackgroundColor: AppColors.background,
      appBarTheme: AppBarTheme(
        centerTitle: true,
        elevation: 0,
        backgroundColor: AppColors.background,
        foregroundColor: AppColors.onSurface,
        systemOverlayStyle: SystemUiOverlayStyle.dark,
        titleTextStyle: AppDisplay.appBarTitle(color: AppColors.onSurface),
      ),
      cardTheme: CardThemeData(
        elevation: 0,
        color: AppColors.cardLight,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadii.card),
          side: const BorderSide(color: AppColors.outline, width: 0.5),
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
          backgroundColor: AppColors.cardLight,
          foregroundColor: AppColors.onSurface,
          elevation: 0,
          minimumSize: const Size(0, 48),
          padding: const EdgeInsets.symmetric(horizontal: 24),
          side: const BorderSide(color: AppColors.secondary, width: 1),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(13),
          ),
          textStyle: const TextStyle(
            fontFamily: 'Roboto',
            fontSize: 14,
            height: 20 / 14,
            fontWeight: FontWeight.w700,
            letterSpacing: 0.1,
            color: AppColors.onSurface,
          ),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: AppColors.primary,
          textStyle: const TextStyle(
            fontFamily: 'Roboto',
            fontSize: 14,
            height: 20 / 14,
            fontWeight: FontWeight.w700,
            letterSpacing: 0.1,
            color: AppColors.primary,
          ),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: AppColors.surfaceContainer,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(13),
          borderSide: const BorderSide(color: AppColors.outline, width: 1),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(13),
          borderSide: const BorderSide(color: AppColors.outline, width: 1),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(13),
          borderSide: const BorderSide(color: AppColors.primary, width: 2),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(13),
          borderSide: const BorderSide(color: AppColors.error, width: 1),
        ),
        focusedErrorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(13),
          borderSide: const BorderSide(color: AppColors.error, width: 2),
        ),
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        labelStyle: const TextStyle(
          fontFamily: 'Roboto',
          color: AppColors.onSurfaceVariant,
          fontSize: 14,
          fontWeight: FontWeight.w400,
        ),
        hintStyle: const TextStyle(
          fontFamily: 'Roboto',
          color: AppColors.onSurfaceVariant,
          fontSize: 14,
          fontWeight: FontWeight.w400,
        ),
        floatingLabelStyle: const TextStyle(
          fontFamily: 'Roboto',
          color: AppColors.primary,
          fontSize: 14,
          fontWeight: FontWeight.w400,
        ),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: AppColors.cardLight,
        disabledColor: AppColors.secondaryContainer,
        selectedColor: AppColors.primary,
        secondarySelectedColor: AppColors.primary,
        checkmarkColor: Colors.white,
        shape: const StadiumBorder(
          side: BorderSide(color: AppColors.outline),
        ),
        side: const BorderSide(color: AppColors.outline),
        labelStyle: const TextStyle(
          fontFamily: 'Roboto',
          fontSize: 12,
          height: 16 / 12,
          fontWeight: FontWeight.w500,
          letterSpacing: 0.5,
          color: AppColors.onSurface,
        ),
        secondaryLabelStyle: AppChips.selectedLabelStyle,
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: AppColors.cardLight,
        elevation: 0,
        indicatorColor: AppColors.primary.withValues(alpha: 0.10),
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return const TextStyle(
              fontFamily: 'Roboto',
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: AppColors.primary,
            );
          }
          return const TextStyle(
            fontFamily: 'Roboto',
            fontSize: 12,
            fontWeight: FontWeight.w500,
            color: AppColors.onSurfaceVariant,
          );
        }),
        iconTheme: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return const IconThemeData(color: AppColors.primary, size: 24);
          }
          return const IconThemeData(
              color: AppColors.onSurfaceVariant, size: 22);
        }),
      ),
      bottomNavigationBarTheme: const BottomNavigationBarThemeData(
        backgroundColor: AppColors.cardLight,
        elevation: 0,
        selectedItemColor: AppColors.primary,
        unselectedItemColor: AppColors.onSurfaceVariant,
        selectedLabelStyle: TextStyle(
          fontFamily: 'Roboto',
          fontSize: 12,
          fontWeight: FontWeight.w700,
        ),
        unselectedLabelStyle: TextStyle(
          fontFamily: 'Roboto',
          fontSize: 12,
          fontWeight: FontWeight.w500,
        ),
        type: BottomNavigationBarType.fixed,
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: AppColors.cardLight,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadii.dialog),
        ),
        titleTextStyle: textTheme.titleLarge?.copyWith(
          color: AppColors.onSurface,
        ),
        contentTextStyle: textTheme.bodyMedium?.copyWith(
          color: AppColors.onSurface,
        ),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: AppColors.cardLight,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(AppRadii.sheetTop)),
        ),
      ),
      dividerTheme: const DividerThemeData(
        color: AppColors.outline,
        thickness: 1,
      ),
      switchTheme: SwitchThemeData(
        trackColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return AppColors.primary;
          }
          return AppColors.outline;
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
        side: const BorderSide(color: AppColors.outline),
      ),
      radioTheme: RadioThemeData(
        fillColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return AppColors.primary;
          }
          return AppColors.onSurfaceVariant;
        }),
      ),
      segmentedButtonTheme: SegmentedButtonThemeData(
        style: ButtonStyle(
          backgroundColor: WidgetStateProperty.resolveWith((states) {
            if (states.contains(WidgetState.selected)) {
              return AppColors.primary;
            }
            return AppColors.cardLight;
          }),
          foregroundColor: WidgetStateProperty.resolveWith((states) {
            if (states.contains(WidgetState.selected)) {
              return Colors.white;
            }
            return AppColors.onSurface;
          }),
          side: const WidgetStatePropertyAll(
            BorderSide(color: AppColors.outline),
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
      snackBarTheme: const SnackBarThemeData(
        backgroundColor: AppColors.secondary,
        contentTextStyle: TextStyle(
          fontFamily: 'Roboto',
          color: AppColors.background,
        ),
        actionTextColor: AppColors.azulOnDark,
      ),
      progressIndicatorTheme:
          const ProgressIndicatorThemeData(color: AppColors.primary),
      tabBarTheme: TabBarThemeData(
        labelColor: AppColors.onSurface,
        unselectedLabelColor: AppColors.onSurfaceVariant,
        indicatorColor: AppColors.primary,
        labelStyle: textTheme.labelLarge,
        unselectedLabelStyle: textTheme.labelLarge,
      ),
      searchBarTheme: SearchBarThemeData(
        backgroundColor: const WidgetStatePropertyAll(AppColors.cardLight),
        elevation: const WidgetStatePropertyAll(0),
        hintStyle: const WidgetStatePropertyAll(
          TextStyle(
            fontFamily: 'Roboto',
            color: AppColors.onSurfaceVariant,
          ),
        ),
        textStyle: const WidgetStatePropertyAll(
          TextStyle(
            fontFamily: 'Roboto',
            color: AppColors.onSurface,
          ),
        ),
        shape: WidgetStatePropertyAll(
          RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(13),
            side: const BorderSide(color: AppColors.outline),
          ),
        ),
      ),
      listTileTheme: const ListTileThemeData(
        textColor: AppColors.onSurface,
        iconColor: AppColors.onSurfaceVariant,
      ),
      iconTheme: const IconThemeData(color: AppColors.onSurfaceVariant),
    );
  }
}

class DarkTheme {
  static ThemeData get theme {
    final colorScheme = ColorScheme.dark(
      primary: AppColors.primary,
      onPrimary: AppColors.onPrimary,
      primaryContainer: const Color(0xFF1E3A5C),
      onPrimaryContainer: AppColors.primaryContainer,
      secondary: AppColors.darkTextSecondary,
      secondaryContainer: AppColors.darkSurface,
      surface: AppColors.scaffoldDark,
      onSurface: AppColors.darkText,
      surfaceContainerHighest: AppColors.darkSurface,
      error: AppColors.darkError,
      errorContainer: AppColors.darkErrorContainer,
      onError: AppColors.scaffoldDark,
      outline: AppColors.darkBorder,
      outlineVariant: AppColors.darkSurface,
    );

    final textTheme =
        _buildTextTheme(AppColors.darkText, AppColors.darkTextSecondary);

    return ThemeData(
      useMaterial3: true,
      fontFamily: 'Roboto',
      colorScheme: colorScheme,
      textTheme: textTheme,
      scaffoldBackgroundColor: AppColors.scaffoldDark,
      appBarTheme: AppBarTheme(
        centerTitle: true,
        elevation: 0,
        backgroundColor: AppColors.scaffoldDark,
        foregroundColor: AppColors.darkText,
        systemOverlayStyle: SystemUiOverlayStyle.light,
        titleTextStyle: AppDisplay.appBarTitle(color: AppColors.darkText),
      ),
      cardTheme: CardThemeData(
        elevation: 0,
        color: AppColors.cardDark,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadii.card),
          side: const BorderSide(color: AppColors.darkBorder, width: 0.5),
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
          backgroundColor: AppColors.cardDark,
          foregroundColor: AppColors.darkText,
          elevation: 0,
          minimumSize: const Size(0, 48),
          padding: const EdgeInsets.symmetric(horizontal: 24),
          side: const BorderSide(color: AppColors.darkBorder, width: 1),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(13),
          ),
          textStyle: const TextStyle(
            fontFamily: 'Roboto',
            fontSize: 14,
            height: 20 / 14,
            fontWeight: FontWeight.w700,
            letterSpacing: 0.1,
            color: AppColors.darkText,
          ),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: AppColors.azulOnDark,
          textStyle: const TextStyle(
            fontFamily: 'Roboto',
            fontSize: 14,
            height: 20 / 14,
            fontWeight: FontWeight.w700,
            letterSpacing: 0.1,
            color: AppColors.azulOnDark,
          ),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: AppColors.cardDark,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(13),
          borderSide: const BorderSide(color: AppColors.darkBorder, width: 1),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(13),
          borderSide: const BorderSide(color: AppColors.darkBorder, width: 1),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(13),
          borderSide: const BorderSide(color: AppColors.primary, width: 2),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(13),
          borderSide: const BorderSide(color: AppColors.darkError, width: 1),
        ),
        focusedErrorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(13),
          borderSide: const BorderSide(color: AppColors.darkError, width: 2),
        ),
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        labelStyle: const TextStyle(
          fontFamily: 'Roboto',
          color: AppColors.darkTextSecondary,
          fontSize: 14,
          fontWeight: FontWeight.w400,
        ),
        hintStyle: const TextStyle(
          fontFamily: 'Roboto',
          color: AppColors.darkTextSecondary,
          fontSize: 14,
          fontWeight: FontWeight.w400,
        ),
        floatingLabelStyle: const TextStyle(
          fontFamily: 'Roboto',
          color: AppColors.azulOnDark,
          fontSize: 14,
          fontWeight: FontWeight.w400,
        ),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: AppColors.cardDark,
        disabledColor: AppColors.darkSurface,
        selectedColor: AppColors.primary,
        secondarySelectedColor: AppColors.primary,
        checkmarkColor: Colors.white,
        shape: const StadiumBorder(
          side: BorderSide(color: AppColors.darkBorder),
        ),
        side: const BorderSide(color: AppColors.darkBorder),
        labelStyle: const TextStyle(
          fontFamily: 'Roboto',
          fontSize: 12,
          height: 16 / 12,
          fontWeight: FontWeight.w500,
          letterSpacing: 0.5,
          color: AppColors.darkText,
        ),
        secondaryLabelStyle: AppChips.selectedLabelStyle,
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: AppColors.cardDark,
        elevation: 0,
        indicatorColor: AppColors.primary.withValues(alpha: 0.20),
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return const TextStyle(
              fontFamily: 'Roboto',
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: AppColors.azulOnDark,
            );
          }
          return const TextStyle(
            fontFamily: 'Roboto',
            fontSize: 12,
            fontWeight: FontWeight.w500,
            color: AppColors.darkTextSecondary,
          );
        }),
        iconTheme: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return const IconThemeData(color: AppColors.azulOnDark, size: 24);
          }
          return const IconThemeData(
              color: AppColors.darkTextSecondary, size: 22);
        }),
      ),
      bottomNavigationBarTheme: const BottomNavigationBarThemeData(
        backgroundColor: AppColors.cardDark,
        elevation: 0,
        selectedItemColor: AppColors.azulOnDark,
        unselectedItemColor: AppColors.darkTextSecondary,
        selectedLabelStyle: TextStyle(
          fontFamily: 'Roboto',
          fontSize: 12,
          fontWeight: FontWeight.w700,
        ),
        unselectedLabelStyle: TextStyle(
          fontFamily: 'Roboto',
          fontSize: 12,
          fontWeight: FontWeight.w500,
        ),
        type: BottomNavigationBarType.fixed,
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: AppColors.cardDark,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadii.dialog),
        ),
        titleTextStyle: textTheme.titleLarge?.copyWith(
          color: AppColors.darkText,
        ),
        contentTextStyle: textTheme.bodyMedium?.copyWith(
          color: AppColors.darkText,
        ),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: AppColors.cardDark,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(AppRadii.sheetTop)),
        ),
      ),
      dividerTheme: const DividerThemeData(
        color: AppColors.darkBorder,
        thickness: 1,
      ),
      switchTheme: SwitchThemeData(
        trackColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return AppColors.primary;
          }
          return AppColors.darkBorder;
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
        side: const BorderSide(color: AppColors.darkBorder),
      ),
      radioTheme: RadioThemeData(
        fillColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return AppColors.primary;
          }
          return AppColors.darkTextSecondary;
        }),
      ),
      segmentedButtonTheme: SegmentedButtonThemeData(
        style: ButtonStyle(
          backgroundColor: WidgetStateProperty.resolveWith((states) {
            if (states.contains(WidgetState.selected)) {
              return AppColors.primary;
            }
            return AppColors.cardDark;
          }),
          foregroundColor: WidgetStateProperty.resolveWith((states) {
            if (states.contains(WidgetState.selected)) {
              return Colors.white;
            }
            return AppColors.darkText;
          }),
          side: const WidgetStatePropertyAll(
            BorderSide(color: AppColors.darkBorder),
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
      snackBarTheme: const SnackBarThemeData(
        backgroundColor: AppColors.cardDark,
        contentTextStyle: TextStyle(
          fontFamily: 'Roboto',
          color: AppColors.background,
        ),
        actionTextColor: AppColors.azulOnDark,
      ),
      progressIndicatorTheme:
          const ProgressIndicatorThemeData(color: AppColors.primary),
      tabBarTheme: TabBarThemeData(
        labelColor: AppColors.darkText,
        unselectedLabelColor: AppColors.darkTextSecondary,
        indicatorColor: AppColors.primary,
        labelStyle: textTheme.labelLarge,
        unselectedLabelStyle: textTheme.labelLarge,
      ),
      searchBarTheme: SearchBarThemeData(
        backgroundColor: const WidgetStatePropertyAll(AppColors.cardDark),
        elevation: const WidgetStatePropertyAll(0),
        hintStyle: const WidgetStatePropertyAll(
          TextStyle(
            fontFamily: 'Roboto',
            color: AppColors.darkTextSecondary,
          ),
        ),
        textStyle: const WidgetStatePropertyAll(
          TextStyle(
            fontFamily: 'Roboto',
            color: AppColors.darkText,
          ),
        ),
        shape: WidgetStatePropertyAll(
          RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(13),
            side: const BorderSide(color: AppColors.darkBorder),
          ),
        ),
      ),
      listTileTheme: const ListTileThemeData(
        textColor: AppColors.darkText,
        iconColor: AppColors.darkTextSecondary,
      ),
      iconTheme: const IconThemeData(color: AppColors.darkTextSecondary),
    );
  }
}
