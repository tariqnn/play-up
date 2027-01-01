import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

/// PlayUp colours, taken from the app icon: night navy, the violet of the P
/// and the green of "Up". Neutral colours follow light and dark mode.
class AppColors {
  /// Set by the app whenever light or dark mode changes.
  static bool night = false;

  static Color get background =>
      night ? const Color(0xFF070C1D) : const Color(0xFFF3F5FB);
  static Color get surface =>
      night ? const Color(0xFF111833) : const Color(0xFFFFFFFF);
  static Color get raised =>
      night ? const Color(0xFF1A2347) : const Color(0xFFEBEEF8);
  static Color get ink =>
      night ? const Color(0xFFF3F5FF) : const Color(0xFF0B1230);
  static Color get muted =>
      night ? const Color(0xFFA3ACCC) : const Color(0xFF59627F);
  static Color get line =>
      night ? const Color(0xFF232D55) : const Color(0xFFE1E5F1);

  /// The brand violet, for actions and selected things.
  static Color get violet =>
      night ? const Color(0xFFA592FF) : const Color(0xFF5B35E8);
  static const violetFill = Color(0xFF6540F0);

  /// Older screens call the main colour `purple`.
  static Color get purple => violet;

  /// Good news: money, open spots, wins.
  static Color get green =>
      night ? const Color(0xFF7FE07A) : const Color(0xFF14803C);

  /// Waiting for someone else.
  static Color get amber =>
      night ? const Color(0xFFF5B942) : const Color(0xFF9A6200);

  /// The bright green of "Up". Only on dark surfaces.
  static const lime = Color(0xFF8BE85A);

  static const dark = Color(0xFF0B1230);
  static const dark2 = Color(0xFF17204A);
  static const gold = Color(0xFFF5B942);
  static const danger = Color(0xFFE5484D);

  static const brandGradient = LinearGradient(
    begin: Alignment.topRight,
    end: Alignment.bottomLeft,
    colors: [Color(0xFF7C3AED), Color(0xFF5B5BEA), Color(0xFF4FA8C9)],
  );
  static const nightGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0xFF1B2250), Color(0xFF0B1230)],
  );
}

/// Headline type, used for names, numbers and titles.
TextStyle display(double size, {Color? color, FontWeight? weight}) => TextStyle(
  fontFamily: 'Display',
  fontFamilyFallback: const ['BodyArabic'],
  fontSize: size,
  height: 1.2,
  fontWeight: weight ?? FontWeight.w700,
  color: color ?? AppColors.ink,
);

ThemeData playUpPlayerDarkTheme() => playUpTheme(Brightness.dark);

ThemeData playUpTheme(Brightness brightness) {
  final night = brightness == Brightness.dark;
  Color pick(int light, int dark) => Color(night ? dark : light);
  final ink = pick(0xFF0B1230, 0xFFF3F5FF);
  final muted = pick(0xFF59627F, 0xFFA3ACCC);
  final surface = pick(0xFFFFFFFF, 0xFF111833);
  final raised = pick(0xFFEBEEF8, 0xFF1A2347);
  final line = pick(0xFFE1E5F1, 0xFF232D55);
  final background = pick(0xFFF3F5FB, 0xFF070C1D);
  final violet = pick(0xFF5B35E8, 0xFFA592FF);
  final scheme =
      ColorScheme.fromSeed(
        seedColor: const Color(0xFF6540F0),
        brightness: brightness,
      ).copyWith(
        primary: violet,
        onPrimary: pick(0xFFFFFFFF, 0xFF0B1230),
        primaryContainer: pick(0xFFE9E4FF, 0xFF2A2468),
        onPrimaryContainer: pick(0xFF32179B, 0xFFE4DEFF),
        secondary: pick(0xFF14803C, 0xFF7FE07A),
        secondaryContainer: raised,
        onSecondaryContainer: ink,
        surface: surface,
        surfaceContainerLow: surface,
        surfaceContainer: surface,
        surfaceContainerHigh: raised,
        surfaceContainerHighest: raised,
        onSurface: ink,
        onSurfaceVariant: muted,
        outline: pick(0xFF8790AD, 0xFF59648F),
        outlineVariant: line,
        error: pick(0xFFC62F34, 0xFFFF8A8A),
      );
  final base = ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    fontFamily: 'Body',
    fontFamilyFallback: const ['BodyArabic'],
  );
  final shape = RoundedRectangleBorder(borderRadius: BorderRadius.circular(16));
  TextStyle head(double size) => TextStyle(
    fontFamily: 'Display',
    fontFamilyFallback: const ['BodyArabic'],
    fontSize: size,
    height: 1.22,
    fontWeight: FontWeight.w700,
    color: ink,
  );
  final button = TextStyle(
    fontFamily: 'Display',
    fontFamilyFallback: const ['BodyArabic'],
    fontSize: 15,
    fontWeight: FontWeight.w600,
    height: 1.2,
  );
  OutlineInputBorder field(Color color, [double width = 1]) =>
      OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: BorderSide(color: color, width: width),
      );
  return base.copyWith(
    scaffoldBackgroundColor: background,
    canvasColor: surface,
    splashFactory: InkSparkle.splashFactory,
    textTheme: base.textTheme
        .copyWith(
          headlineMedium: head(28),
          headlineSmall: head(25),
          titleLarge: head(20),
          titleMedium: head(16),
          bodyLarge: base.textTheme.bodyLarge!.copyWith(height: 1.5),
          bodyMedium: base.textTheme.bodyMedium!.copyWith(height: 1.45),
        )
        .apply(bodyColor: ink, displayColor: ink),
    appBarTheme: AppBarTheme(
      backgroundColor: background,
      foregroundColor: ink,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      centerTitle: false,
      titleTextStyle: head(19),
    ),
    cardTheme: CardThemeData(
      color: surface,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      margin: const EdgeInsets.only(bottom: 12),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: surface,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 17),
      hintStyle: TextStyle(color: muted),
      prefixIconColor: muted,
      border: field(line),
      enabledBorder: field(line),
      focusedBorder: field(violet, 2),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style:
          FilledButton.styleFrom(
            minimumSize: const Size(48, 52),
            shape: shape,
            textStyle: button,
          ).copyWith(
            backgroundColor: WidgetStateProperty.resolveWith(
              (states) => states.contains(WidgetState.disabled)
                  ? raised
                  : const Color(0xFF6540F0),
            ),
            foregroundColor: WidgetStateProperty.resolveWith(
              (states) =>
                  states.contains(WidgetState.disabled) ? muted : Colors.white,
            ),
          ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(48, 52),
        foregroundColor: ink,
        backgroundColor: surface,
        shape: shape,
        side: BorderSide(color: line, width: 1.4),
        textStyle: button,
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        minimumSize: const Size(48, 48),
        foregroundColor: violet,
        textStyle: button.copyWith(fontSize: 14),
      ),
    ),
    iconButtonTheme: IconButtonThemeData(
      style: IconButton.styleFrom(
        minimumSize: const Size(48, 48),
        foregroundColor: ink,
      ),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: surface,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      indicatorColor: scheme.primaryContainer,
    ),
    navigationRailTheme: NavigationRailThemeData(
      backgroundColor: surface,
      indicatorColor: scheme.primaryContainer,
    ),
    chipTheme: base.chipTheme.copyWith(
      shape: const StadiumBorder(),
      side: BorderSide(color: line),
      backgroundColor: surface,
      selectedColor: scheme.primaryContainer,
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
    ),
    dividerTheme: DividerThemeData(color: line, space: 24),
    dialogTheme: DialogThemeData(
      backgroundColor: surface,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(26)),
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: surface,
      modalBackgroundColor: surface,
      surfaceTintColor: Colors.transparent,
      showDragHandle: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: const Color(0xFF17204A),
      contentTextStyle: const TextStyle(
        color: Colors.white,
        fontFamily: 'Body',
        fontFamilyFallback: ['BodyArabic'],
        fontWeight: FontWeight.w600,
      ),
      shape: shape,
    ),
    pageTransitionsTheme: const PageTransitionsTheme(
      builders: {
        TargetPlatform.android: PredictiveBackPageTransitionsBuilder(),
        TargetPlatform.iOS: CupertinoPageTransitionsBuilder(),
      },
    ),
  );
}
