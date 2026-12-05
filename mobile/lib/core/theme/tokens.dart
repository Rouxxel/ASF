import 'package:material_ui/material_ui.dart';

/// Obsidian Aero design tokens. All colors, gradients, shadows and durations
/// used by the UI come from here.
abstract final class AsfColors {
  /// Obsidian Void: app canvas.
  static const Color main = Color(0xFF070709);

  /// Blood Lacquer: glass tints and active containers.
  static const Color secondary = Color(0xFF5C0A14);

  /// Crimson Pulse: CTAs, focus, active states.
  static const Color accent = Color(0xFFFF1E38);

  /// Phosphor Emerald: telemetry and success.
  static const Color extra = Color(0xFF00F078);

  /// Smoked Chrome: frames, borders, inactive controls.
  static const Color chrome = Color(0xFF1A1D24);

  /// Muted Silver: secondary labels and metadata.
  static const Color silver = Color(0xFF9BA1AE);

  /// Primary text.
  static const Color text = Color(0xFFF2F4F7);

  /// Pure white used for specular highlights.
  static const Color white = Color(0xFFFFFFFF);

  /// Pure black used for shadows.
  static const Color black = Color(0xFF000000);

  /// Metallic bezel stops (liquid chrome frames).
  static const Color chromeLight = Color(0xFF3A3F4B);
  static const Color chromeDark = Color(0xFF14161B);
  static const Color chromeMid = Color(0xFF2B303A);

  /// Glass rim colors.
  static const Color glassBorderTop = Color(0x3DFFFFFF); // 24% white
  static const Color glassBorderBottom = Color(0x38FF1E38); // 22% accent
}

abstract final class AsfGradients {
  /// Smoked Aero glass base fill (165deg).
  static const LinearGradient glass = LinearGradient(
    begin: Alignment(-0.26, -0.97),
    end: Alignment(0.26, 0.97),
    colors: [Color(0x595C0A14), Color(0xE0070709)],
  );

  /// Gel button gloss overlay; covers the top 48% of the button.
  static const LinearGradient gloss = LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: [Color(0x66FFFFFF), Color(0x0DFFFFFF), Color(0x00FFFFFF)],
    stops: [0.0, 0.48, 0.49],
  );

  /// Brushed metal bezel.
  static const LinearGradient chromeFrame = LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: [AsfColors.chromeLight, AsfColors.chromeDark, AsfColors.chromeMid],
  );
}

abstract final class AsfShadows {
  /// Panel depth shadow: 0 12px 32px rgba(0,0,0,0.85).
  static const List<BoxShadow> depth = [
    BoxShadow(color: Color(0xD9000000), offset: Offset(0, 12), blurRadius: 32),
  ];

  /// Accent bloom: 0 0 16px rgba(255,30,56,0.5).
  static const List<BoxShadow> glowAccent = [
    BoxShadow(color: Color(0x80FF1E38), blurRadius: 16),
  ];

  /// Emerald bloom: 0 0 14px rgba(0,240,120,0.45).
  static const List<BoxShadow> glowExtra = [
    BoxShadow(color: Color(0x7300F078), blurRadius: 14),
  ];

  /// Text protection: 0 1px 3px rgba(0,0,0,0.9).
  static const List<Shadow> text = [
    Shadow(color: Color(0xE6000000), offset: Offset(0, 1), blurRadius: 3),
  ];
}

abstract final class AsfDurations {
  /// Diagonal sheen sweep on primary CTAs.
  static const Duration sheen = Duration(milliseconds: 450);

  /// Slow breathing glow for status indicators.
  static const Duration pulse = Duration(milliseconds: 2500);

  /// Button press compression.
  static const Duration press = Duration(milliseconds: 120);

  /// Scale applied to a pressed button.
  static const double pressScale = 0.97;
}

/// Glass blur parameters.
abstract final class AsfGlass {
  static const double blurSigma = 18;
}
