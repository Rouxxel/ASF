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
