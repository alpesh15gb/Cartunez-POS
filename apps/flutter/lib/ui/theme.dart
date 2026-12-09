import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import 'prefs.dart';

class Brand {
  // Retail POS palette: dark slate frame (as on shop.cartunez.in), a clear
  // blue for actions and selection, green for taking payment.
  static const teal = Color(0xFF1D5FD1); // primary action blue (name kept for old call sites)
  static const tealDeep = Color(0xFF164AA6);
  static const tealBright = Color(0xFF8AB8FF); // primary on dark surfaces
  static const tealTint = Color(0xFFE4EDFD);
  static const cyan = Color(0xFF00C2F0); // storefront accent: nav selection
  static const red = Color(0xFFD91424); // logo red
  static const pay = Color(0xFF12803F);
  static const payDeep = Color(0xFF0D6A33);
  static const payTint = Color(0xFFE1F4E8);
  static const upi = Color(0xFF5B34C9);
  static const upiTint = Color(0xFFEDE7FB);
  static const ink = Color(0xFF121722);
  static const muted = Color(0xFF586378);
  static const canvas = Color(0xFFEEF1F6);
  static const line = Color(0xFFE0E5ED);
  static const neutralTint = Color(0xFFE8ECF2);
  static const sidebar = Color(0xFF121722);
  static const sidebarHover = Color(0xFF1C2433);
  static const sidebarSelection = Color(0xFF243048);
  static const sidebarLine = Color(0xFF2A3447);
  static const sidebarText = Color(0xFFC6CFDD);
  static const sidebarMuted = Color(0xFF8C98AD);
  static const danger = Color(0xFFB42318);
  static const dangerTint = Color(0xFFFDECEA);
  static const warning = Color(0xFF8A5A00);
  static const warningTint = Color(0xFFFFF4DB);

  /// Module colours: each workspace gets one, on the home launcher tiles and
  /// the workspace heading, so staff learn sections by colour as well as name.
  static const modules = <String, Color>{
    '/home': Color(0xFF1D5FD1),
    '/counter': Color(0xFF12803F),
    '/orders': Color(0xFF1D5FD1),
    '/catalog': Color(0xFFC2560C),
    '/purchasing': Color(0xFF5B34C9),
    '/people': Color(0xFF0E7C86),
    '/shift': Color(0xFFB4235A),
    '/settings': Color(0xFF586378),
  };

  static Color module(String root) => modules[root] ?? teal;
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
  field: Colors.white,
  container: Color(0xFFF6F8FB),
  containerHigh: Brand.neutralTint,
  line: Brand.line,
  outline: Color(0xFFB3BDCC),
  selection: Brand.tealTint,
  onSelection: Color(0xFF123E8C),
  focus: Brand.teal,
  lineWidth: 1,
  snack: Brand.ink,
);

const _dark = _Palette(
  brightness: Brightness.dark,
  primary: Brand.tealBright,
  ink: Color(0xFFEAF0F8),
  muted: Color(0xFFA9B5C8),
  canvas: Color(0xFF0C1018),
  surface: Color(0xFF161D2B),
  field: Color(0xFF1B2333),
  container: Color(0xFF1B2333),
  containerHigh: Color(0xFF253046),
  line: Brand.sidebarLine,
  outline: Color(0xFF5E6B82),
  selection: Color(0xFF203A66),
  onSelection: Color(0xFFCFE0FF),
  focus: Brand.tealBright,
  lineWidth: 1,
  snack: Brand.sidebarHover,
);

/// High-contrast light: pure white surfaces, near-black text and heavy borders
/// for bright shop floors and low-vision staff.
const _highContrast = _Palette(
  brightness: Brightness.light,
  primary: Color(0xFF0B3F9E),
  ink: Colors.black,
  muted: Brand.ink,
  canvas: Colors.white,
  surface: Colors.white,
  field: Colors.white,
  container: Colors.white,
  containerHigh: Color(0xFFE9EFF5),
  line: Color(0xFF1A1A1A),
  outline: Color(0xFF1A1A1A),
  selection: Color(0xFFC9DBFB),
  onSelection: Color(0xFF082F75),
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
    tertiary: Brand.pay,
    onTertiary: Colors.white,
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
  final hc = appearance == Appearance.highContrast;
  const radius = BorderRadius.all(Radius.circular(12));
  const chipRadius = BorderRadius.all(Radius.circular(9));
  final side = BorderSide(color: p.line, width: p.lineWidth);
  final controlSide = BorderSide(color: p.outline, width: p.lineWidth);
  // High contrast: disabled buttons stay readable (dark grey text on light
  // grey) instead of Material's 38% grey on 12% grey.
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
      headlineSmall: TextStyle(fontWeight: FontWeight.w800, letterSpacing: -0.5, color: p.ink),
      labelLarge: const TextStyle(fontWeight: FontWeight.w700),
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
    chipTheme: ChipThemeData(
      shape: RoundedRectangleBorder(borderRadius: chipRadius, side: side),
      side: side,
      backgroundColor: p.surface,
      selectedColor: dark ? p.selection : p.primary,
      secondarySelectedColor: dark ? p.selection : p.primary,
      checkmarkColor: dark ? p.onSelection : Colors.white,
      labelStyle: TextStyle(fontWeight: FontWeight.w600, fontSize: 13, color: p.ink),
      secondaryLabelStyle: TextStyle(fontWeight: FontWeight.w700, fontSize: 13, color: dark ? p.onSelection : Colors.white),
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
    ),
    segmentedButtonTheme: SegmentedButtonThemeData(
      style: ButtonStyle(
        shape: const WidgetStatePropertyAll(RoundedRectangleBorder(borderRadius: radius)),
        side: WidgetStatePropertyAll(BorderSide(color: p.line, width: p.lineWidth)),
        backgroundColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? (dark ? p.selection : p.primary) : p.surface),
        foregroundColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? (dark ? p.onSelection : Colors.white) : p.ink),
        textStyle: const WidgetStatePropertyAll(TextStyle(fontWeight: FontWeight.w700)),
      ),
    ),
    listTileTheme: ListTileThemeData(
      shape: const RoundedRectangleBorder(borderRadius: radius),
      selectedColor: p.onSelection,
      selectedTileColor: p.selection,
    ),
    tooltipTheme: TooltipThemeData(
      decoration: BoxDecoration(color: dark ? p.containerHigh : Brand.ink, borderRadius: BorderRadius.circular(6)),
      textStyle: const TextStyle(color: Colors.white, fontSize: 12),
    ),
    popupMenuTheme: PopupMenuThemeData(
      color: p.surface,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: radius, side: side),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: p.surface,
      indicatorColor: p.selection,
      surfaceTintColor: Colors.transparent,
    ),
    tabBarTheme: TabBarThemeData(
      labelColor: p.primary,
      unselectedLabelColor: p.muted,
      indicatorColor: p.primary,
      dividerColor: p.line,
      labelStyle: const TextStyle(fontWeight: FontWeight.w700),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: p.field,
      hoverColor: Colors.transparent,
      isDense: true,
      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
      border: OutlineInputBorder(borderRadius: radius, borderSide: controlSide),
      enabledBorder: OutlineInputBorder(borderRadius: radius, borderSide: hc ? controlSide : BorderSide(color: p.outline.withValues(alpha: 0.75))),
      focusedBorder: OutlineInputBorder(borderRadius: radius, borderSide: BorderSide(color: p.focus, width: p.lineWidth + 1)),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        // 48dp minimum keeps touch targets comfortable on shop-floor tablets.
        minimumSize: const Size(64, 48),
        shape: const RoundedRectangleBorder(borderRadius: radius),
        textStyle: const TextStyle(fontWeight: FontWeight.w700),
        disabledBackgroundColor: hc ? hcDisabledFill : null,
        disabledForegroundColor: hc ? hcDisabledText : null,
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(64, 48),
        foregroundColor: p.ink,
        backgroundColor: p.surface,
        disabledForegroundColor: hc ? hcDisabledText : null,
        disabledBackgroundColor: hc ? const Color(0xFFEDEDED) : null,
        side: BorderSide(color: hc ? p.outline : p.outline.withValues(alpha: 0.8), width: p.lineWidth),
        shape: const RoundedRectangleBorder(borderRadius: radius),
        textStyle: const TextStyle(fontWeight: FontWeight.w700),
      ),
    ),
    textButtonTheme: hc ? TextButtonThemeData(style: TextButton.styleFrom(disabledForegroundColor: hcDisabledText)) : null,
    dialogTheme: DialogThemeData(
      backgroundColor: p.surface,
      surfaceTintColor: Colors.transparent,
      titleTextStyle: TextStyle(fontSize: 20, fontWeight: FontWeight.w800, letterSpacing: -0.3, color: p.ink),
      shape: RoundedRectangleBorder(
        borderRadius: const BorderRadius.all(Radius.circular(16)),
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
