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

  // AESTHETIC.md section 2 names. Where the hex value matches a token above
  // they are aliases, so both spellings stay valid.

  /// `obsidianVoid` (#070709), alias of [main].
  static const Color obsidianVoid = main;

  /// `bloodLacquer` (#5C0A14), alias of [secondary].
  static const Color bloodLacquer = secondary;

  /// `crimsonPulse` (#FF1E38), alias of [accent].
  static const Color crimsonPulse = accent;

  /// `phosphorEmerald` (#00F078), alias of [extra].
  static const Color phosphorEmerald = extra;

  /// `amberPeak` (#FFB800): LED visualizer mid band and VFD numerals.
  static const Color amberPeak = Color(0xFFFFB800);

  /// `smokedChrome` (#1A1D24), alias of [chrome].
  static const Color smokedChrome = chrome;

  /// `textPrimary` (#F2F4F7), alias of [text].
  static const Color textPrimary = text;

  /// `textMuted` (#9BA1AE), alias of [silver].
  static const Color textMuted = silver;

  /// `specularWhite` (#FFFFFF), alias of [white]. Use only at 8% to 45%
  /// opacity, e.g. [specularRim] or [glossTop].
  static const Color specularWhite = white;

  // Section 3 material colors.

  /// Smoked glass top/left rim: rgba(255,255,255,0.22).
  static const Color specularRim = Color(0x38FFFFFF);

  /// Smoked glass bottom/right rim: rgba(255,30,56,0.18).
  static const Color crimsonRim = Color(0x2EFF1E38);

  /// Inner top highlight line: rgba(255,255,255,0.25).
  static const Color innerHighlight = Color(0x40FFFFFF);

  /// Gel gloss start: rgba(255,255,255,0.42).
  static const Color glossTop = Color(0x6BFFFFFF);

  /// Gel gloss end: rgba(255,255,255,0.04).
  static const Color glossBottom = Color(0x0AFFFFFF);

  /// Header bottom hairline: crimsonPulse at 35%.
  static const Color crimsonHairline = Color(0x59FF1E38);

  /// Brushed metal streaks: white at 4% (spec range 3% to 6%).
  static const Color brushedStreak = Color(0x0AFFFFFF);

  /// LCD/VFD dot-matrix grid: white at 5% (spec range 4% to 6%).
  static const Color dotMatrix = Color(0x0DFFFFFF);

  /// Diagonal sheen streak: rgba(255,255,255,0.35).
  static const Color sheen = Color(0x59FFFFFF);

  /// Opaque approximation of the smoked glass stack (blood lacquer over
  /// obsidian) for Material surfaces that cannot blur their backdrop.
  static const Color glassSurface = Color(0xF2140A0E);

  /// Modal barrier behind sheets and dialogs.
  static const Color scrim = Color(0x99000000);

  /// Crimson press/focus overlay at 20%.
  static const Color crimsonOverlay = Color(0x33FF1E38);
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

  /// Liquid chrome housing for headers and hardware faceplates (section 3.C),
  /// alias of [chromeFrame].
  static const LinearGradient liquidChrome = chromeFrame;

  /// Gel gloss at the exact section 3.B values (0.42 to 0.04 over the top
  /// 48%). [gloss] keeps its original values for existing widgets.
  static const LinearGradient gelGloss = LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: [AsfColors.glossTop, AsfColors.glossBottom, Color(0x00FFFFFF)],
    stops: [0.0, 0.48, 0.49],
  );

  /// Recessed smoked-chrome bevel for inactive gel controls (section 3.B).
  static const LinearGradient recessedChrome = LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: [AsfColors.chromeDark, AsfColors.chrome, AsfColors.chromeMid],
  );

  /// Recessed LCD/VFD well fill with a darker top edge (section 3.D).
  static const LinearGradient vfdWell = LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: [AsfColors.black, AsfColors.obsidianVoid],
    stops: [0.0, 0.18],
  );

  /// Curved glass glare across the upper diagonal of an LCD/VFD well.
  static const LinearGradient vfdGlare = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0x1FFFFFFF), Color(0x08FFFFFF), Color(0x00FFFFFF)],
    stops: [0.0, 0.45, 0.46],
  );

  /// Diagonal 45 degree sheen streak for primary CTAs (section 6).
  static const LinearGradient sheen = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0x00FFFFFF), AsfColors.sheen, Color(0x00FFFFFF)],
    stops: [0.4, 0.5, 0.6],
  );

  /// Storage capacity fill: emerald to amber to crimson (section 7.E).
  static const LinearGradient capacity = LinearGradient(
    colors: [
      AsfColors.phosphorEmerald,
      AsfColors.amberPeak,
      AsfColors.crimsonPulse,
    ],
  );

  /// Background edge vignette toward obsidianVoid (section 6).
  static const RadialGradient vignette = RadialGradient(
    radius: 0.9,
    colors: [Color(0x00070709), Color(0xB3070709)],
    stops: [0.55, 1.0],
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

  /// Gel outer bloom when pressed/active: 0 0 16px rgba(255,30,56,0.45).
  static const List<BoxShadow> gelBloom = [
    BoxShadow(color: Color(0x73FF1E38), blurRadius: 16),
  ];

  /// Gel inner glow (inset 0 0 12px rgba(255,30,56,0.65)). Flutter has no
  /// inset BoxShadow; paint it with a radial gradient or a blurred stroke.
  static const Color gelInnerGlowColor = Color(0xA6FF1E38);

  /// Blur radius of the gel inner glow.
  static const double gelInnerGlowBlur = 12;

  /// Amber bloom for VFD elements.
  static const List<BoxShadow> glowAmber = [
    BoxShadow(color: Color(0x73FFB800), blurRadius: 14),
  ];

  /// Soft outer glow for glowing VFD/LCD numerals drawn in [color].
  static List<Shadow> vfdGlow(Color color) => [
    Shadow(color: color.withValues(alpha: 0.6), blurRadius: 8),
    Shadow(color: color.withValues(alpha: 0.3), blurRadius: 18),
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

  /// Scale applied to a pressed hardware key or orb.
  static const double hardwarePressScale = 0.95;

  /// Orb cross-fade between the inactive and active bases.
  static const Duration orbFade = Duration(milliseconds: 180);

  /// One full background drift and breathing cycle.
  static const Duration backgroundDrift = Duration(seconds: 24);

  /// Maximum background breathing scale (breathes from 1.0 to this).
  static const double backgroundBreathScale = 1.05;

  /// Upper bound for the in-app intro.
  static const Duration intro = Duration(milliseconds: 1200);
}

/// Glass blur parameters.
abstract final class AsfGlass {
  static const double blurSigma = 18;
}
