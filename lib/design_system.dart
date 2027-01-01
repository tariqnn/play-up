import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

/// PlayUp is black and white. The only colour on a page is the ball.
class AppColors {
  /// Set by the app whenever black or white is chosen.
  static bool night = true;

  static Color get background =>
      night ? const Color(0xFF000000) : const Color(0xFFFFFFFF);
  static Color get surface =>
      night ? const Color(0xFF0D0D0D) : const Color(0xFFFFFFFF);
  static Color get raised =>
      night ? const Color(0xFF1B1B1B) : const Color(0xFFF1F1F1);
  static Color get ink =>
      night ? const Color(0xFFFFFFFF) : const Color(0xFF0A0A0A);
  static Color get muted =>
      night ? const Color(0xFFA0A0A0) : const Color(0xFF636363);
  static Color get line =>
      night ? const Color(0xFF262626) : const Color(0xFFE2E2E2);

  /// What stands on [ink] when ink fills a button.
  static Color get onInk => background;

  /// Older screens use these names for the main colour, for good news and for
  /// waiting. Words and icons carry that meaning now, not a colour.
  static Color get violet => ink;
  static Color get purple => ink;
  static Color get green => ink;
  static Color get amber => muted;
  static Color get gold => ink;

  static const dark = Color(0xFF0A0A0A);
  static const dark2 = Color(0xFF1B1B1B);

  /// A panel that is always dark, so that it stands out on white too.
  static Color get panel => night ? const Color(0xFF161616) : dark;

  /// Quiet words on a dark panel.
  static const onDark = Color(0xFFB4B4B4);
  static const danger = Color(0xFFE5342B);
}

/// Wide type for names and titles.
TextStyle display(double size, {Color? color, FontWeight? weight}) => TextStyle(
  fontFamily: 'Display',
  fontFamilyFallback: const ['DisplayArabic'],
  fontSize: size,
  height: 1.18,
  letterSpacing: size >= 24 ? -size * .022 : 0,
  fontWeight: weight ?? FontWeight.w700,
  color: color ?? AppColors.ink,
);

/// Tall, tight type for times, scores and distances.
TextStyle digits(double size, {Color? color, FontWeight? weight}) => TextStyle(
  fontFamily: 'Score',
  fontFamilyFallback: const ['DisplayArabic'],
  fontSize: size,
  height: 1,
  fontWeight: weight ?? FontWeight.w800,
  fontFeatures: const [FontFeature.tabularFigures()],
  color: color ?? AppColors.ink,
);

/// Courts are rectangles with barely rounded corners; people and balls are
/// round. Nothing else gets a shape.
const courtRadius = 10.0;

ThemeData playUpPlayerDarkTheme() => playUpTheme(Brightness.dark);

ThemeData playUpTheme(Brightness brightness) {
  final night = brightness == Brightness.dark;
  Color pick(int light, int dark) => Color(night ? dark : light);
  final ink = pick(0xFF0A0A0A, 0xFFFFFFFF);
  final paper = pick(0xFFFFFFFF, 0xFF000000);
  final muted = pick(0xFF636363, 0xFFA0A0A0);
  final surface = pick(0xFFFFFFFF, 0xFF0D0D0D);
  final raised = pick(0xFFF1F1F1, 0xFF1B1B1B);
  final line = pick(0xFFE2E2E2, 0xFF262626);
  final error = pick(0xFFC8261E, 0xFFFF6B61);
  final scheme = ColorScheme(
    brightness: brightness,
    primary: ink,
    onPrimary: paper,
    primaryContainer: raised,
    onPrimaryContainer: ink,
    secondary: ink,
    onSecondary: paper,
    secondaryContainer: raised,
    onSecondaryContainer: ink,
    tertiary: muted,
    onTertiary: paper,
    error: error,
    onError: paper,
    surface: surface,
    onSurface: ink,
    onSurfaceVariant: muted,
    surfaceContainerLowest: surface,
    surfaceContainerLow: surface,
    surfaceContainer: surface,
    surfaceContainerHigh: raised,
    surfaceContainerHighest: raised,
    surfaceTint: Colors.transparent,
    outline: pick(0xFF8A8A8A, 0xFF6E6E6E),
    outlineVariant: line,
    inverseSurface: ink,
    onInverseSurface: paper,
    inversePrimary: paper,
  );
  final base = ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    fontFamily: 'Body',
    fontFamilyFallback: const ['BodyArabic'],
  );
  final shape = RoundedRectangleBorder(
    borderRadius: BorderRadius.circular(courtRadius),
  );
  TextStyle head(double size) => display(size, color: ink);
  final buttonText = TextStyle(
    fontFamily: 'Display',
    fontFamilyFallback: const ['DisplayArabic'],
    fontSize: 15,
    fontWeight: FontWeight.w700,
    height: 1.2,
  );
  OutlineInputBorder field(Color color, [double width = 1]) =>
      OutlineInputBorder(
        borderRadius: BorderRadius.circular(courtRadius),
        borderSide: BorderSide(color: color, width: width),
      );
  return base.copyWith(
    scaffoldBackgroundColor: paper,
    canvasColor: surface,
    splashFactory: InkSparkle.splashFactory,
    textSelectionTheme: TextSelectionThemeData(
      cursorColor: ink,
      selectionColor: ink.withValues(alpha: .2),
      selectionHandleColor: ink,
    ),
    textTheme: base.textTheme
        .copyWith(
          headlineMedium: head(28),
          headlineSmall: head(25),
          titleLarge: head(20),
          titleMedium: head(16),
          bodyLarge: base.textTheme.bodyLarge!.copyWith(
            height: 1.5,
            letterSpacing: 0,
          ),
          bodyMedium: base.textTheme.bodyMedium!.copyWith(
            height: 1.45,
            letterSpacing: 0,
          ),
        )
        .apply(bodyColor: ink, displayColor: ink),
    appBarTheme: AppBarTheme(
      backgroundColor: paper,
      foregroundColor: ink,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      centerTitle: false,
      titleTextStyle: head(18),
    ),
    cardTheme: CardThemeData(
      color: surface,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      margin: const EdgeInsets.only(bottom: 12),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(courtRadius),
        side: BorderSide(color: line),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: raised,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 18),
      hintStyle: TextStyle(color: muted),
      labelStyle: TextStyle(color: muted),
      floatingLabelStyle: TextStyle(color: ink, fontWeight: FontWeight.w600),
      prefixIconColor: muted,
      suffixIconColor: muted,
      border: field(Colors.transparent),
      enabledBorder: field(Colors.transparent),
      focusedBorder: field(ink, 2),
      errorBorder: field(error),
      focusedErrorBorder: field(error, 2),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style:
          FilledButton.styleFrom(
            minimumSize: const Size(48, 54),
            shape: shape,
            textStyle: buttonText,
          ).copyWith(
            backgroundColor: WidgetStateProperty.resolveWith(
              (states) => states.contains(WidgetState.disabled) ? raised : ink,
            ),
            foregroundColor: WidgetStateProperty.resolveWith(
              (states) => states.contains(WidgetState.disabled) ? muted : paper,
            ),
          ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(48, 54),
        foregroundColor: ink,
        shape: shape,
        side: BorderSide(color: night ? const Color(0xFF4A4A4A) : ink),
        textStyle: buttonText,
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        minimumSize: const Size(48, 48),
        foregroundColor: ink,
        textStyle: buttonText.copyWith(fontSize: 13.5),
      ),
    ),
    iconButtonTheme: IconButtonThemeData(
      style: IconButton.styleFrom(
        minimumSize: const Size(48, 48),
        foregroundColor: ink,
      ),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: paper,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      indicatorColor: raised,
    ),
    navigationRailTheme: NavigationRailThemeData(
      backgroundColor: paper,
      indicatorColor: raised,
      selectedIconTheme: IconThemeData(color: ink),
      unselectedIconTheme: IconThemeData(color: muted),
    ),
    chipTheme: base.chipTheme.copyWith(
      shape: shape,
      side: BorderSide(color: line),
      backgroundColor: surface,
      selectedColor: ink,
      checkmarkColor: paper,
      secondaryLabelStyle: TextStyle(color: paper),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
    ),
    dividerTheme: DividerThemeData(color: line, space: 24, thickness: 1),
    dialogTheme: DialogThemeData(
      backgroundColor: night ? const Color(0xFF141414) : surface,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: night ? const Color(0xFF0D0D0D) : surface,
      modalBackgroundColor: night ? const Color(0xFF0D0D0D) : surface,
      surfaceTintColor: Colors.transparent,
      showDragHandle: true,
      dragHandleColor: pick(0xFFBDBDBD, 0xFF4A4A4A),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
      ),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: ink,
      actionTextColor: paper,
      contentTextStyle: TextStyle(
        color: paper,
        fontFamily: 'Body',
        fontFamilyFallback: const ['BodyArabic'],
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
