import 'package:material_ui/material_ui.dart';

import 'tokens.dart';

const String asfSansFamily = 'Inter';
const String asfMonoFamily = 'JetBrainsMono';

/// Dark Material 3 theme for the Obsidian Aero look.
ThemeData asfTheme() {
  const scheme = ColorScheme(
    brightness: Brightness.dark,
    primary: AsfColors.accent,
    onPrimary: AsfColors.text,
    secondary: AsfColors.extra,
    onSecondary: AsfColors.main,
    tertiary: AsfColors.secondary,
    onTertiary: AsfColors.text,
    error: AsfColors.accent,
    onError: AsfColors.text,
    surface: AsfColors.main,
    onSurface: AsfColors.text,
    onSurfaceVariant: AsfColors.silver,
    surfaceContainerHighest: AsfColors.chrome,
    outline: AsfColors.silver,
    outlineVariant: AsfColors.chrome,
  );

  final base = ThemeData(
    useMaterial3: true,
    brightness: Brightness.dark,
    colorScheme: scheme,
    scaffoldBackgroundColor: AsfColors.main,
    canvasColor: AsfColors.main,
    fontFamily: asfSansFamily,
  );

  return base.copyWith(
    textTheme: _textTheme(base.textTheme),
    appBarTheme: const AppBarTheme(
      backgroundColor: AsfColors.main,
      foregroundColor: AsfColors.text,
      elevation: 0,
    ),
    // Material component defaults in the Aero style, so stock widgets that
    // are not yet replaced by core/theme components still read as smoked
    // glass and chrome.
    dialogTheme: const DialogThemeData(
      backgroundColor: AsfColors.glassSurface,
      surfaceTintColor: Colors.transparent,
      shadowColor: AsfColors.black,
      elevation: 24,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.all(Radius.circular(20)),
        side: BorderSide(color: AsfColors.specularRim),
      ),
      titleTextStyle: TextStyle(
        fontFamily: asfSansFamily,
        fontSize: 20,
        fontWeight: FontWeight.w600,
        color: AsfColors.textPrimary,
      ),
      contentTextStyle: TextStyle(
        fontFamily: asfSansFamily,
        fontSize: 14,
        color: AsfColors.textPrimary,
      ),
    ),
    snackBarTheme: const SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: AsfColors.glassSurface,
      actionTextColor: AsfColors.crimsonPulse,
      elevation: 12,
      contentTextStyle: TextStyle(
        fontFamily: asfSansFamily,
        fontSize: 14,
        color: AsfColors.textPrimary,
      ),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.all(Radius.circular(14)),
        side: BorderSide(color: AsfColors.crimsonRim),
      ),
    ),
    bottomSheetTheme: const BottomSheetThemeData(
      backgroundColor: AsfColors.glassSurface,
      modalBackgroundColor: AsfColors.glassSurface,
      surfaceTintColor: Colors.transparent,
      shadowColor: AsfColors.black,
      modalBarrierColor: AsfColors.scrim,
      showDragHandle: true,
      dragHandleColor: AsfColors.chromeLight,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        side: BorderSide(color: AsfColors.specularRim),
      ),
    ),
    switchTheme: SwitchThemeData(
      thumbColor: WidgetStateProperty.resolveWith(
        (states) => states.contains(WidgetState.selected)
            ? AsfColors.textPrimary
            : AsfColors.textMuted,
      ),
      trackColor: WidgetStateProperty.resolveWith(
        (states) => states.contains(WidgetState.selected)
            ? AsfColors.crimsonPulse
            : AsfColors.chromeDark,
      ),
      trackOutlineColor: WidgetStateProperty.resolveWith(
        (states) => states.contains(WidgetState.selected)
            ? AsfColors.crimsonPulse
            : AsfColors.chromeLight,
      ),
    ),
    sliderTheme: const SliderThemeData(
      activeTrackColor: AsfColors.crimsonPulse,
      inactiveTrackColor: AsfColors.chromeDark,
      thumbColor: AsfColors.textPrimary,
      overlayColor: AsfColors.crimsonOverlay,
      activeTickMarkColor: AsfColors.textPrimary,
      inactiveTickMarkColor: AsfColors.chromeLight,
      valueIndicatorColor: AsfColors.bloodLacquer,
      valueIndicatorTextStyle: TextStyle(
        fontFamily: asfMonoFamily,
        color: AsfColors.textPrimary,
      ),
    ),
    chipTheme: const ChipThemeData(
      backgroundColor: AsfColors.chromeDark,
      selectedColor: AsfColors.crimsonPulse,
      disabledColor: AsfColors.chrome,
      checkmarkColor: AsfColors.textPrimary,
      side: BorderSide(color: AsfColors.chromeLight),
      shape: StadiumBorder(),
      labelStyle: TextStyle(
        fontFamily: asfSansFamily,
        color: AsfColors.textPrimary,
      ),
      secondaryLabelStyle: TextStyle(
        fontFamily: asfSansFamily,
        color: AsfColors.textPrimary,
      ),
    ),
    progressIndicatorTheme: const ProgressIndicatorThemeData(
      color: AsfColors.crimsonPulse,
      linearTrackColor: AsfColors.chromeDark,
      circularTrackColor: AsfColors.chromeDark,
    ),
  );
}

TextTheme _textTheme(TextTheme base) {
  final sans = base.apply(
    fontFamily: asfSansFamily,
    bodyColor: AsfColors.text,
    displayColor: AsfColors.text,
  );
  TextStyle mono(TextStyle? s) => (s ?? const TextStyle()).copyWith(
    fontFamily: asfMonoFamily,
    color: AsfColors.text,
  );
  // Telemetry-style roles use the monospace family.
  return sans.copyWith(
    labelSmall: mono(sans.labelSmall),
    labelMedium: mono(sans.labelMedium),
  );
}
