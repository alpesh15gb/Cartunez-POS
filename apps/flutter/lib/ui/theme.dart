import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import 'prefs.dart';

class Brand {
  static const teal = Color(0xFF0F766E);
  static const tealDeep = Color(0xFF0B625C);
  static const tealBright = Color(0xFF77E1D4);
  static const tealTint = Color(0xFFDDF3F0);
  static const ink = Color(0xFF14233B);
  static const muted = Color(0xFF52637A);
  static const canvas = Color(0xFFF1F4F8);
  static const line = Color(0xFFD9E2EC);
  static const neutralTint = Color(0xFFE9EFF5);
  static const sidebar = Color(0xFF101D32);
  static const sidebarHover = Color(0xFF1C2D47);
  static const sidebarSelection = Color(0xFF183E4B);
  static const sidebarLine = Color(0xFF364861);
  static const sidebarText = Color(0xFFCFD9E8);
  static const sidebarMuted = Color(0xFFA9B9CF);
  static const danger = Color(0xFF9A3A26);
  static const dangerTint = Color(0xFFFBEBE7);
  static const warning = Color(0xFF855A07);
  static const warningTint = Color(0xFFFDF3DF);
}

/// The palette that changes between light, dark and high-contrast light.
class _Palette {
  const _Palette({
    required this.brightness,
    required this.primary,
    required this.ink,
    required this.muted,
    required this.canvas,
    required this.surface,
    required this.field,
    required this.container,
    required this.containerHigh,
    required this.line,
    required this.outline,
    required this.selection,
    required this.onSelection,
    required this.focus,
    required this.lineWidth,
    required this.snack,
  });
  final Brightness brightness;
  final Color primary;
  final Color ink;
  final Color muted;
  final Color canvas;
  final Color surface;
  final Color field;
  final Color container;
  final Color containerHigh;
  final Color line;
  final Color outline;
  final Color selection;
  final Color onSelection;
  final Color focus;
  final double lineWidth;
  final Color snack;
}

const _light = _Palette(
  brightness: Brightness.light,
  primary: Brand.teal,
  ink: Brand.ink,
  muted: Brand.muted,
  canvas: Brand.canvas,
  surface: Colors.white,
  field: Color(0xFFF7F9FC),
  container: Brand.canvas,
  containerHigh: Brand.neutralTint,
  line: Brand.line,
  outline: Color(0xFF7A8AA0),
  selection: Brand.tealTint,
  onSelection: Color(0xFF13534E),
  focus: Brand.teal,
  lineWidth: 1,
  snack: Brand.ink,
);

const _dark = _Palette(
  brightness: Brightness.dark,
  primary: Brand.tealBright,
  ink: Color(0xFFEAF0F8),
  muted: Color(0xFFB0C0D5),
  canvas: Color(0xFF0B1424),
  surface: Brand.sidebar,
  field: Color(0xFF15243A),
  container: Color(0xFF16253B),
  containerHigh: Color(0xFF223550),
  line: Brand.sidebarLine,
  outline: Color(0xFF7E91AD),
  selection: Brand.sidebarSelection,
  onSelection: Color(0xFFB4F4EC),
  focus: Brand.tealBright,
  lineWidth: 1,
  snack: Brand.sidebarHover,
);

/// High-contrast light: pure white surfaces, near-black text and heavy borders
/// for bright shop floors and low-vision staff.
const _highContrast = _Palette(
  brightness: Brightness.light,
  primary: Color(0xFF00514C),
  ink: Colors.black,
  muted: Brand.ink,
  canvas: Colors.white,
  surface: Colors.white,
  field: Colors.white,
  container: Colors.white,
  containerHigh: Color(0xFFE9EFF5),
  line: Color(0xFF1A1A1A),
  outline: Color(0xFF1A1A1A),
  selection: Color(0xFFBEEDE6),
  onSelection: Color(0xFF003C38),
  focus: Color(0xFF0050C8),
  lineWidth: 1.6,
  snack: Colors.black,
);

ThemeData buildTheme([Appearance appearance = Appearance.light]) {
  final p = switch (appearance) {
    Appearance.light => _light,
    Appearance.dark => _dark,
    Appearance.highContrast => _highContrast,
  };
  final dark = p.brightness == Brightness.dark;
  final scheme = ColorScheme.fromSeed(
    seedColor: Brand.teal,
    brightness: p.brightness,
    primary: p.primary,
    onPrimary: dark ? Brand.sidebar : Colors.white,
    primaryContainer: p.selection,
    onPrimaryContainer: p.onSelection,
    secondary: dark ? Brand.sidebarText : Brand.muted,
    onSecondary: dark ? Brand.sidebar : Colors.white,
    secondaryContainer: p.selection,
    onSecondaryContainer: p.onSelection,
    surface: p.surface,
    surfaceTint: Colors.transparent,
    surfaceBright: p.surface,
    surfaceDim: p.containerHigh,
    surfaceContainerLowest: p.surface,
    surfaceContainerLow: p.field,
    surfaceContainer: p.container,
    surfaceContainerHigh: p.containerHigh,
    surfaceContainerHighest: p.containerHigh,
    onSurface: p.ink,
    onSurfaceVariant: p.muted,
    outline: p.outline,
    outlineVariant: p.line,
    error: dark ? const Color(0xFFFF9C85) : Brand.danger,
    onError: dark ? const Color(0xFF401709) : Colors.white,
    contrastLevel: appearance == Appearance.highContrast ? 1 : 0,
  );
  const radius = BorderRadius.all(Radius.circular(10));
  final side = BorderSide(color: p.line, width: p.lineWidth);
  final controlSide = BorderSide(color: p.outline, width: p.lineWidth);
  // High contrast: disabled buttons stay readable (dark grey text on light
  // grey) instead of Material's 38% grey on 12% grey.
  final hc = appearance == Appearance.highContrast;
  const hcDisabledText = Color(0xFF3D3D3D);
  const hcDisabledFill = Color(0xFFDADADA);
  return ThemeData(
    useMaterial3: true,
    brightness: p.brightness,
    // The web uses the bundled font so pages never wait on a font download.
    fontFamily: kIsWeb ? 'CartunezSans' : null,
    colorScheme: scheme,
    scaffoldBackgroundColor: p.canvas,
    visualDensity: VisualDensity.standard,
    splashFactory: kIsWeb ? InkRipple.splashFactory : InkSparkle.splashFactory,
    textTheme: TextTheme(
      headlineMedium: TextStyle(fontWeight: FontWeight.w800, letterSpacing: -0.8, color: p.ink),
      titleLarge: TextStyle(fontWeight: FontWeight.w700, letterSpacing: -0.3, color: p.ink),
      titleMedium: TextStyle(fontWeight: FontWeight.w700, color: p.ink),
      bodyMedium: TextStyle(color: p.ink),
      bodySmall: TextStyle(color: p.muted, fontWeight: appearance == Appearance.highContrast ? FontWeight.w500 : null),
    ),
    cardTheme: CardThemeData(
      elevation: 0,
      color: p.surface,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(borderRadius: const BorderRadius.all(Radius.circular(14)), side: side),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: p.field,
      isDense: true,
      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
      border: OutlineInputBorder(borderRadius: radius, borderSide: controlSide),
      enabledBorder: OutlineInputBorder(borderRadius: radius, borderSide: controlSide),
      focusedBorder: OutlineInputBorder(borderRadius: radius, borderSide: BorderSide(color: p.focus, width: p.lineWidth + 1)),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size(64, 46),
        shape: const RoundedRectangleBorder(borderRadius: radius),
        textStyle: const TextStyle(fontWeight: FontWeight.w700),
        disabledBackgroundColor: hc ? hcDisabledFill : null,
        disabledForegroundColor: hc ? hcDisabledText : null,
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(64, 42),
        foregroundColor: p.ink,
        disabledForegroundColor: hc ? hcDisabledText : null,
        disabledBackgroundColor: hc ? const Color(0xFFEDEDED) : null,
        side: controlSide,
        shape: const RoundedRectangleBorder(borderRadius: radius),
        textStyle: const TextStyle(fontWeight: FontWeight.w600),
      ),
    ),
    textButtonTheme: hc ? TextButtonThemeData(style: TextButton.styleFrom(disabledForegroundColor: hcDisabledText)) : null,
    dialogTheme: DialogThemeData(
      backgroundColor: p.surface,
      shape: RoundedRectangleBorder(
        borderRadius: const BorderRadius.all(Radius.circular(18)),
        side: appearance == Appearance.highContrast ? side : BorderSide.none,
      ),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: p.snack,
      contentTextStyle: const TextStyle(color: Colors.white),
      width: 460,
    ),
    dividerTheme: DividerThemeData(color: p.line, space: 1, thickness: p.lineWidth),
    focusColor: appearance == Appearance.highContrast ? p.focus.withValues(alpha: 0.2) : null,
    pageTransitionsTheme: const PageTransitionsTheme(builders: {
      TargetPlatform.android: FadeForwardsPageTransitionsBuilder(),
      TargetPlatform.windows: FadeForwardsPageTransitionsBuilder(),
    }),
  );
}
