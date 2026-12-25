import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import 'prefs.dart';

class Brand {
  // Cartunez palette, taken from the logo: sky blue for actions and selection,
  // charcoal black for ink and the hero surfaces, the logo red as a small
  // brand accent, green only for taking payment. Field names are kept for
  // existing call sites.
  static const sky = Color(0xFF01AFFB); // logo sky blue (highlights, dark-mode actions)
  static const teal = Color(0xFF007BC0); // primary action: the logo sky, deepened to read on white
  static const tealDeep = Color(0xFF005A8E); // 7:1 with white text
  static const tealBright = Color(0xFF3EC1FF); // primary on dark surfaces
  static const tealTint = Color(0xFFE4F5FE);
  static const cyan = Color(0xFF5CCBFF); // selection accent on dark surfaces
  static const red = Color(0xFFE6131F); // logo red
  static const redTint = Color(0xFFFDE7E8);
  static const pay = Color(0xFF0F8A4A);
  static const payDeep = Color(0xFF0B6E3B);
  static const payTint = Color(0xFFE6F6EC);
  static const upi = Color(0xFF6A3DE8);
  static const upiTint = Color(0xFFF0EBFE);
  static const ink = Color(0xFF17181C); // logo black
  static const muted = Color(0xFF5E636D);
  static const canvas = Color(0xFFF4F6F8);
  static const line = Color(0xFFE4E7EB);
  static const neutralTint = Color(0xFFEEF1F4);
  // Dark brand surfaces (sign-in on dark, totals).
  static const sidebar = Color(0xFF111215);
  static const sidebarHover = Color(0xFF1C1E22);
  static const sidebarSelection = Color(0xFF0B3A57);
  static const sidebarLine = Color(0xFF2A2D33);
  static const sidebarText = Color(0xFFC6CAD1);
  static const sidebarMuted = Color(0xFF8C929C);
  static const danger = Color(0xFFC62828);
  static const dangerTint = Color(0xFFFDEDED);
  static const warning = Color(0xFF9A5B00);
  static const warningTint = Color(0xFFFFF4DC);

  /// Module accents. The redesign keeps one accent for every workspace, so
  /// colour means "action" or "status", never "which section".
  static const modules = <String, Color>{};

  static Color module(String root) => modules[root] ?? teal;
}

/// Spacing, radius and elevation tokens shared by every screen.
class Tokens {
  static const s1 = 4.0;
  static const s2 = 8.0;
  static const s3 = 12.0;
  static const s4 = 16.0;
  static const s5 = 20.0;
  static const s6 = 24.0;
  static const s8 = 32.0;

  static const rSm = 8.0;
  static const rMd = 12.0;
  static const rLg = 16.0;
  static const rXl = 20.0;

  /// Soft shadow for floating surfaces (cart dock, sheets, cards on hover).
  static const shadowSoft = [
    BoxShadow(color: Color(0x0A17181C), blurRadius: 2, offset: Offset(0, 1)),
    BoxShadow(color: Color(0x0F17181C), blurRadius: 16, offset: Offset(0, 6)),
  ];

  /// Lifted shadow for things that sit above the page (phone cart bar).
  static const shadowLift = [
    BoxShadow(color: Color(0x1A17181C), blurRadius: 24, offset: Offset(0, 10)),
  ];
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
  container: Color(0xFFF7F8FA),
  containerHigh: Brand.neutralTint,
  line: Brand.line,
  outline: Color(0xFFC9CED7),
  selection: Brand.tealTint,
  onSelection: Color(0xFF005A8E),
  focus: Brand.teal,
  lineWidth: 1,
  snack: Brand.ink,
);

const _dark = _Palette(
  brightness: Brightness.dark,
  primary: Brand.tealBright,
  ink: Color(0xFFEFF1F4),
  muted: Color(0xFFA6ACB6),
  canvas: Color(0xFF0D0E11),
  surface: Color(0xFF16181C),
  field: Color(0xFF1D2025),
  container: Color(0xFF1D2025),
  containerHigh: Color(0xFF272A30),
  line: Color(0xFF2C3037),
  outline: Color(0xFF535A66),
  selection: Color(0xFF0B3A57),
  onSelection: Color(0xFFCDEBFF),
  focus: Brand.tealBright,
  lineWidth: 1,
  snack: Color(0xFF272A30),
);

/// High-contrast light: pure white surfaces, near-black text and heavy borders
/// for bright shop floors and low-vision staff.
const _highContrast = _Palette(
  brightness: Brightness.light,
  primary: Color(0xFF00528A),
  ink: Colors.black,
  muted: Brand.ink,
  canvas: Colors.white,
  surface: Colors.white,
  field: Colors.white,
  container: Colors.white,
  containerHigh: Color(0xFFE8F1F7),
  line: Color(0xFF1A1A1A),
  outline: Color(0xFF1A1A1A),
  selection: Color(0xFFC6E7FA),
  onSelection: Color(0xFF00385F),
  focus: Color(0xFF005A99),
  lineWidth: 1.6,
  snack: Colors.black,
);

/// The interface typeface, bundled so every platform renders the same.
const appFont = 'Inter';

/// Fallback for glyphs Inter lacks (the bundled Roboto has the rupee sign too).
const appFontFallback = ['CartunezSans'];

ThemeData buildTheme([Appearance appearance = Appearance.light]) {
  final p = switch (appearance) {
    Appearance.light => _light,
    Appearance.dark => _dark,
    Appearance.highContrast => _highContrast,
  };
  final dark = p.brightness == Brightness.dark;
  final hc = appearance == Appearance.highContrast;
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
    contrastLevel: hc ? 1 : 0,
  );
  const radius = BorderRadius.all(Radius.circular(Tokens.rMd));
  final side = BorderSide(color: p.line, width: p.lineWidth);
  final controlSide = BorderSide(color: hc ? p.outline : p.line, width: p.lineWidth);
  // High contrast: disabled buttons stay readable (dark grey text on light
  // grey) instead of Material's 38% grey on 12% grey.
  const hcDisabledText = Color(0xFF3D3D3D);
  const hcDisabledFill = Color(0xFFDADADA);
  TextStyle t(double size, FontWeight weight, {double spacing = 0, Color? color, double? height}) =>
      TextStyle(fontFamily: appFont, fontSize: size, fontWeight: weight, letterSpacing: spacing, color: color ?? p.ink, height: height);
  final textTheme = TextTheme(
    displaySmall: t(34, FontWeight.w800, spacing: -1.2),
    headlineLarge: t(30, FontWeight.w800, spacing: -1.0),
    headlineMedium: t(26, FontWeight.w800, spacing: -0.8),
    headlineSmall: t(22, FontWeight.w700, spacing: -0.5),
    titleLarge: t(18, FontWeight.w700, spacing: -0.3),
    titleMedium: t(15, FontWeight.w600, spacing: -0.1),
    titleSmall: t(13.5, FontWeight.w600),
    bodyLarge: t(15, FontWeight.w400),
    bodyMedium: t(14, FontWeight.w400, height: 1.35),
    bodySmall: t(12.5, hc ? FontWeight.w500 : FontWeight.w400, color: p.muted, height: 1.35),
    labelLarge: t(14, FontWeight.w600, spacing: 0),
    labelMedium: t(12.5, FontWeight.w600, color: p.muted),
    labelSmall: t(11, FontWeight.w600, spacing: 0.3, color: p.muted),
  );
  return ThemeData(
    useMaterial3: true,
    brightness: p.brightness,
    // Bundled so the web, Windows and Android render the same type.
    fontFamily: appFont,
    fontFamilyFallback: appFontFallback,
    colorScheme: scheme,
    scaffoldBackgroundColor: p.canvas,
    visualDensity: VisualDensity.standard,
    splashFactory: kIsWeb ? InkRipple.splashFactory : InkSparkle.splashFactory,
    hoverColor: p.ink.withValues(alpha: 0.04),
    textTheme: textTheme,
    iconTheme: IconThemeData(color: p.muted, size: 22),
    cardTheme: CardThemeData(
      elevation: 0,
      color: p.surface,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(borderRadius: const BorderRadius.all(Radius.circular(Tokens.rLg)), side: side),
    ),
    chipTheme: ChipThemeData(
      shape: StadiumBorder(side: side),
      side: side,
      backgroundColor: p.surface,
      selectedColor: dark ? p.selection : p.ink,
      secondarySelectedColor: dark ? p.selection : p.ink,
      checkmarkColor: dark ? p.onSelection : Colors.white,
      // A WidgetStateColor, because a selected FilterChip ignores
      // secondaryLabelStyle and would otherwise draw ink text on the ink fill.
      labelStyle: TextStyle(fontFamily: appFont, fontWeight: FontWeight.w600, fontSize: 13,
          color: WidgetStateColor.resolveWith((s) => s.contains(WidgetState.selected) ? (dark ? p.onSelection : Colors.white) : p.ink)),
      secondaryLabelStyle: TextStyle(fontFamily: appFont, fontWeight: FontWeight.w600, fontSize: 13, color: dark ? p.onSelection : Colors.white),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
    ),
    segmentedButtonTheme: SegmentedButtonThemeData(
      style: ButtonStyle(
        shape: const WidgetStatePropertyAll(RoundedRectangleBorder(borderRadius: BorderRadius.all(Radius.circular(10)))),
        side: WidgetStatePropertyAll(BorderSide(color: hc ? p.outline : p.line, width: p.lineWidth)),
        backgroundColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? (dark ? p.selection : p.ink) : p.surface),
        foregroundColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? (dark ? p.onSelection : Colors.white) : p.muted),
        textStyle: const WidgetStatePropertyAll(TextStyle(fontFamily: appFont, fontWeight: FontWeight.w600, fontSize: 13.5)),
      ),
    ),
    listTileTheme: ListTileThemeData(
      shape: const RoundedRectangleBorder(borderRadius: radius),
      selectedColor: p.onSelection,
      selectedTileColor: p.selection,
      iconColor: p.muted,
      titleTextStyle: TextStyle(fontFamily: appFont, fontSize: 14.5, fontWeight: FontWeight.w600, color: p.ink),
      subtitleTextStyle: TextStyle(fontFamily: appFont, fontSize: 12.5, color: p.muted),
    ),
    tooltipTheme: TooltipThemeData(
      decoration: BoxDecoration(color: dark ? p.containerHigh : Brand.ink, borderRadius: BorderRadius.circular(Tokens.rSm)),
      textStyle: const TextStyle(fontFamily: appFont, color: Colors.white, fontSize: 12, fontWeight: FontWeight.w500),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
    ),
    popupMenuTheme: PopupMenuThemeData(
      color: p.surface,
      surfaceTintColor: Colors.transparent,
      elevation: 8,
      shadowColor: const Color(0x3317181C),
      shape: RoundedRectangleBorder(borderRadius: radius, side: side),
    ),
    menuTheme: MenuThemeData(
      style: MenuStyle(
        backgroundColor: WidgetStatePropertyAll(p.surface),
        surfaceTintColor: const WidgetStatePropertyAll(Colors.transparent),
        shape: WidgetStatePropertyAll(RoundedRectangleBorder(borderRadius: radius, side: side)),
      ),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: p.surface,
      indicatorColor: p.selection,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      height: 66,
      labelTextStyle: WidgetStateProperty.resolveWith((s) => TextStyle(fontFamily: appFont, 
          fontSize: 11.5,
          fontWeight: s.contains(WidgetState.selected) ? FontWeight.w700 : FontWeight.w500,
          color: s.contains(WidgetState.selected) ? p.ink : p.muted)),
      iconTheme: WidgetStateProperty.resolveWith((s) =>
          IconThemeData(size: 23, color: s.contains(WidgetState.selected) ? p.onSelection : p.muted)),
    ),
    tabBarTheme: TabBarThemeData(
      labelColor: p.ink,
      unselectedLabelColor: p.muted,
      indicatorColor: p.primary,
      indicatorSize: TabBarIndicatorSize.label,
      dividerColor: p.line,
      labelStyle: const TextStyle(fontFamily: appFont, fontWeight: FontWeight.w600, fontSize: 14),
      unselectedLabelStyle: const TextStyle(fontFamily: appFont, fontWeight: FontWeight.w500, fontSize: 14),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: p.field,
      hoverColor: Colors.transparent,
      isDense: true,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
      hintStyle: TextStyle(fontFamily: appFont, color: p.muted, fontWeight: FontWeight.w400),
      labelStyle: TextStyle(fontFamily: appFont, color: p.muted),
      prefixIconColor: p.muted,
      suffixIconColor: p.muted,
      border: OutlineInputBorder(borderRadius: radius, borderSide: controlSide),
      enabledBorder: OutlineInputBorder(borderRadius: radius, borderSide: hc ? controlSide : BorderSide(color: p.outline.withValues(alpha: 0.7))),
      focusedBorder: OutlineInputBorder(borderRadius: radius, borderSide: BorderSide(color: p.focus, width: p.lineWidth + 1)),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        // 48dp minimum keeps touch targets comfortable on shop-floor tablets.
        minimumSize: const Size(64, 48),
        padding: const EdgeInsets.symmetric(horizontal: 18),
        elevation: 0,
        shape: const RoundedRectangleBorder(borderRadius: radius),
        textStyle: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14.5, fontFamily: appFont),
        disabledBackgroundColor: hc ? hcDisabledFill : null,
        disabledForegroundColor: hc ? hcDisabledText : null,
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(64, 48),
        padding: const EdgeInsets.symmetric(horizontal: 16),
        foregroundColor: p.ink,
        backgroundColor: p.surface,
        disabledForegroundColor: hc ? hcDisabledText : null,
        disabledBackgroundColor: hc ? const Color(0xFFEDEDED) : null,
        side: BorderSide(color: hc ? p.outline : p.outline.withValues(alpha: 0.85), width: p.lineWidth),
        shape: const RoundedRectangleBorder(borderRadius: radius),
        textStyle: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14.5, fontFamily: appFont),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        shape: const RoundedRectangleBorder(borderRadius: BorderRadius.all(Radius.circular(10))),
        textStyle: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14, fontFamily: appFont),
        disabledForegroundColor: hc ? hcDisabledText : null,
      ),
    ),
    iconButtonTheme: IconButtonThemeData(
      style: IconButton.styleFrom(
        shape: const RoundedRectangleBorder(borderRadius: BorderRadius.all(Radius.circular(10))),
      ),
    ),
    floatingActionButtonTheme: FloatingActionButtonThemeData(
      elevation: 2,
      highlightElevation: 4,
      backgroundColor: p.primary,
      foregroundColor: dark ? Brand.sidebar : Colors.white,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.all(Radius.circular(Tokens.rLg))),
    ),
    badgeTheme: const BadgeThemeData(
      backgroundColor: Brand.red,
      textStyle: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700, fontFamily: appFont),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: p.surface,
      surfaceTintColor: Colors.transparent,
      elevation: 12,
      shadowColor: const Color(0x4017181C),
      titleTextStyle: TextStyle(fontSize: 20, fontWeight: FontWeight.w700, letterSpacing: -0.4, color: p.ink, fontFamily: appFont),
      shape: RoundedRectangleBorder(
        borderRadius: const BorderRadius.all(Radius.circular(Tokens.rXl)),
        side: hc ? side : BorderSide.none,
      ),
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: p.surface,
      surfaceTintColor: Colors.transparent,
      modalBackgroundColor: p.surface,
      showDragHandle: false,
      dragHandleColor: p.outline,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: p.snack,
      elevation: 6,
      shape: const RoundedRectangleBorder(borderRadius: radius),
      contentTextStyle: const TextStyle(color: Colors.white, fontFamily: appFont, fontWeight: FontWeight.w500),
      width: 460,
    ),
    progressIndicatorTheme: ProgressIndicatorThemeData(color: p.primary, linearTrackColor: p.containerHigh),
    switchTheme: SwitchThemeData(
      trackOutlineColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? Colors.transparent : p.outline),
    ),
    dividerTheme: DividerThemeData(color: p.line, space: 1, thickness: p.lineWidth),
    focusColor: hc ? p.focus.withValues(alpha: 0.2) : null,
    pageTransitionsTheme: const PageTransitionsTheme(builders: {
      TargetPlatform.android: FadeForwardsPageTransitionsBuilder(),
      TargetPlatform.windows: FadeForwardsPageTransitionsBuilder(),
    }),
  );
}
