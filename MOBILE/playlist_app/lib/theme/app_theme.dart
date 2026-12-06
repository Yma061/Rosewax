import 'package:flutter/material.dart';

// ── Identité visuelle (la même que l'app Windows et le site) ────────────────
const kAccentRose   = Color(0xFFE8AEB7); // couleur principale
const kAccentSilver = Color(0xFFC0C0C0); // couleur secondaire
const kAccentMauve  = Color(0xFFD9829A); // rose vieux
const kRoseDeep     = Color(0xFF6E4A52); // rose foncé (dégradés)
const kOnAccent     = Color(0xFF2A1A1D); // texte sur fond rose

const kBg     = Color(0xFF17171C);
const kBg2    = Color(0xFF202027);
const kBg3    = Color(0xFF2A2A32);
const kLine   = Color(0xFF33323B);
const kText   = Color(0xFFF5F3F4);
const kMuted  = Color(0xFFA7A9AC);

const kLightBg    = Color(0xFFF5F3F4);
const kLightCard  = Color(0xFFFFFFFF);
const kLightLine  = Color(0xFFE3DEE1);
const kLightMuted = Color(0xFF6B6570);

/// Titres : Space Grotesk, comme le site. La police est variable, d'où
/// fontVariations en plus de fontWeight.
TextStyle display(double size, {Color? color, double weight = 700}) => TextStyle(
      fontFamily: 'SpaceGrotesk',
      fontSize: size,
      fontWeight: weight >= 600 ? FontWeight.w700 : FontWeight.w500,
      fontVariations: [FontVariation('wght', weight)],
      letterSpacing: -0.3,
      height: 1.15,
      color: color,
    );

/// Couleurs qui changent avec le thème.
extension Palette on BuildContext {
  bool get isDark => Theme.of(this).brightness == Brightness.dark;
  Color get muted => isDark ? kMuted : kLightMuted;
  Color get line => isDark ? kLine : kLightLine;
  Color get card => isDark ? kBg2 : kLightCard;
  Color get cardHigh => isDark ? kBg3 : const Color(0xFFEDE8EB);
  Color get fg => isDark ? kText : kBg;
}

ThemeData _base(Brightness b) {
  final dark = b == Brightness.dark;
  final bg = dark ? kBg : kLightBg;
  final card = dark ? kBg2 : kLightCard;
  final fg = dark ? kText : kBg;
  final muted = dark ? kMuted : kLightMuted;
  final line = dark ? kLine : kLightLine;

  final scheme = ColorScheme(
    brightness: b,
    primary: kAccentRose,
    onPrimary: kOnAccent,
    secondary: kAccentSilver,
    onSecondary: kOnAccent,
    error: const Color(0xFFE5736F),
    onError: Colors.white,
    surface: bg,
    onSurface: fg,
    surfaceContainerLowest: bg,
    surfaceContainerLow: card,
    surfaceContainer: card,
    surfaceContainerHigh: dark ? kBg3 : const Color(0xFFEDE8EB),
    surfaceContainerHighest: dark ? kBg3 : const Color(0xFFEDE8EB),
    onSurfaceVariant: muted,
    outline: line,
    outlineVariant: line,
  );

  return ThemeData(
    useMaterial3: true,
    brightness: b,
    colorScheme: scheme,
    scaffoldBackgroundColor: bg,
    cardColor: card,
    dividerColor: line,
    splashFactory: InkSparkle.splashFactory,
    appBarTheme: AppBarTheme(
      backgroundColor: bg,
      foregroundColor: fg,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      scrolledUnderElevation: 0,
      titleTextStyle: display(20, color: fg),
    ),
    textTheme: TextTheme(
      bodyLarge: TextStyle(color: fg),
      bodyMedium: TextStyle(color: fg),
      bodySmall: TextStyle(color: muted),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: card,
      surfaceTintColor: Colors.transparent,
      indicatorColor: kAccentRose.withValues(alpha: dark ? 0.18 : 0.35),
      height: 68,
      labelTextStyle: WidgetStateProperty.resolveWith((s) => TextStyle(
            fontSize: 12,
            fontWeight: s.contains(WidgetState.selected) ? FontWeight.w600 : FontWeight.w500,
            color: s.contains(WidgetState.selected) ? fg : muted,
          )),
      iconTheme: WidgetStateProperty.resolveWith((s) => IconThemeData(
            color: s.contains(WidgetState.selected) ? (dark ? kAccentRose : kOnAccent) : muted,
          )),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: kAccentRose,
        foregroundColor: kOnAccent,
        disabledBackgroundColor: kAccentRose.withValues(alpha: 0.3),
        minimumSize: const Size(0, 50),
        shape: const StadiumBorder(),
        textStyle: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: fg,
        side: BorderSide(color: line, width: 1.2),
        minimumSize: const Size(0, 50),
        shape: const StadiumBorder(),
        textStyle: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(foregroundColor: dark ? kAccentRose : kAccentMauve),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: dark ? kBg3 : const Color(0xFFEDE8EB),
      hintStyle: TextStyle(color: muted),
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: kAccentRose, width: 1.5),
      ),
    ),
    checkboxTheme: CheckboxThemeData(
      fillColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.selected) ? kAccentRose : Colors.transparent),
      checkColor: const WidgetStatePropertyAll(kOnAccent),
      side: BorderSide(color: muted, width: 1.5),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(5)),
    ),
    switchTheme: SwitchThemeData(
      thumbColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.selected) ? kOnAccent : muted),
      trackColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.selected) ? kAccentRose : (dark ? kBg3 : const Color(0xFFE3DEE1))),
      trackOutlineColor: const WidgetStatePropertyAll(Colors.transparent),
    ),
    progressIndicatorTheme: ProgressIndicatorThemeData(
      color: kAccentRose,
      linearTrackColor: kAccentRose.withValues(alpha: 0.18),
    ),
    sliderTheme: SliderThemeData(
      activeTrackColor: kAccentRose,
      inactiveTrackColor: kAccentRose.withValues(alpha: 0.2),
      thumbColor: kAccentRose,
      overlayColor: kAccentRose.withValues(alpha: 0.12),
      trackHeight: 4,
      thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 7),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: card,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      titleTextStyle: display(20, color: fg),
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: card,
      surfaceTintColor: Colors.transparent,
      showDragHandle: true,
      dragHandleColor: muted,
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: dark ? kText : kBg,
      contentTextStyle: TextStyle(color: dark ? kBg : kText),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
    ),
    listTileTheme: ListTileThemeData(iconColor: muted),
  );
}

ThemeData darkTheme() => _base(Brightness.dark);
ThemeData lightTheme() => _base(Brightness.light);
