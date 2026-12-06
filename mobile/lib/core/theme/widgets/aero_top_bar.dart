import 'dart:ui';

import 'package:material_ui/material_ui.dart';

import '../asf_theme.dart';
import '../motion.dart';
import '../tokens.dart';

/// Hardware header bar (AESTHETIC.md section 7.A). Drop-in replacement for
/// `AppBar` in `Scaffold.appBar`.
///
/// Brushed liquid-chrome housing over a smoked Blood Lacquer tint, a 1 px
/// specular top rim and a glowing crimson bottom hairline. Left: a chrome
/// back key when `Navigator.canPop` (it calls `Navigator.maybePop`),
/// otherwise the circular brand badge. Center: [title], embossed and shown
/// uppercase. Right: an optional [status] widget, typically an
/// [AeroStatusLed].
///
/// Set [blurred] when the bar floats over content (the Map screen with
/// `Scaffold.extendBodyBehindAppBar`): the housing turns translucent and blurs
/// what is behind it. The bar pads itself below the system status bar.
class AeroTopBar extends StatelessWidget implements PreferredSizeWidget {
  const AeroTopBar({
    super.key,
    required this.title,
    this.status,
    this.blurred = false,
  });

  /// Header title; rendered in uppercase.
  final String title;

  /// Optional right-side status widget, e.g. an [AeroStatusLed].
  final Widget? status;

  /// Blur and show through the content behind the bar.
  final bool blurred;

  /// Bar height below the system status bar.
  static const double height = 64;

  /// Key of the back key (shown when the route can pop).
  static const Key backKeyKey = ValueKey('aeroTopBar.backKey');

  /// Key of the brand badge (shown on root routes).
  static const Key badgeKey = ValueKey('aeroTopBar.badge');

  /// Brand badge image.
  static const String badgeAsset = 'assets/images/asf_badge.png';

  /// Widest the [status] slot may grow; content scales down to fit.
  static const double maxStatusWidth = 132;

  static const double _rim = 1;

  /// Edge of the square badge and back key; leaves 9.5 dp above and below.
  static const double _keySize = 44;

  @override
  Size get preferredSize => const Size.fromHeight(height);

  @override
  Widget build(BuildContext context) {
    final canPop = _canPop(context);
    final housing = DecoratedBox(
      decoration: BoxDecoration(
        gradient: blurred ? _translucentChrome : AsfGradients.liquidChrome,
      ),
      child: CustomPaint(
        painter: const _BrushedPainter(),
        child: DecoratedBox(
          decoration: const BoxDecoration(
            gradient: _lacquerTint,
            border: Border(
              top: BorderSide(color: AsfColors.specularRim, width: _rim),
            ),
          ),
          child: SafeArea(
            bottom: false,
            child: SizedBox(
              height: height - _rim,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: NavigationToolbar(
                  // The leading slot is forced to the full toolbar height;
                  // centering keeps the badge and back key square.
                  leading: Center(
                    widthFactor: 1,
                    child: canPop ? const _BackKey() : const _BrandBadge(),
                  ),
                  middle: Semantics(
                    header: true,
                    child: _EmbossedTitle(title.toUpperCase()),
                  ),
                  trailing: status == null
                      ? null
                      : ConstrainedBox(
                          constraints: const BoxConstraints(
                            maxWidth: maxStatusWidth,
                            maxHeight: _keySize,
                          ),
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: Alignment.centerRight,
                            child: status,
                          ),
                        ),
                  middleSpacing: 12,
                ),
              ),
            ),
          ),
        ),
      ),
    );
    final bar = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        housing,
        const DecoratedBox(
          decoration: BoxDecoration(
            color: AsfColors.crimsonHairline,
            boxShadow: [
              BoxShadow(color: AsfColors.crimsonHairline, blurRadius: 6),
            ],
          ),
          child: SizedBox(height: _rim),
        ),
      ],
    );
    return Semantics(
      container: true,
      child: blurred
          ? ClipRect(
              child: BackdropFilter(
                filter: ImageFilter.blur(
                  sigmaX: AsfGlass.blurSigma,
                  sigmaY: AsfGlass.blurSigma,
                ),
                child: bar,
              ),
            )
          : bar,
    );
  }

  /// Whether the enclosing route has somewhere to go back to, like the
  /// automatic AppBar back button. Equals Navigator.canPop for a plain
  /// page stack, but is tracked per route so a covered route does not flip.
  static bool _canPop(BuildContext context) {
    final route = ModalRoute.of(context);
    if (route != null) return route.impliesAppBarDismissal;
    return Navigator.maybeOf(context)?.canPop() ?? false;
  }

  /// Liquid chrome at reduced opacity so the backdrop blur shows through.
  static final LinearGradient _translucentChrome = LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: [
      for (final c in AsfGradients.liquidChrome.colors)
        c.withValues(alpha: 0.72),
    ],
  );

  /// Smoked Blood Lacquer tint over the chrome, stronger at the bottom.
  static const LinearGradient _lacquerTint = LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: [Color(0x0D5C0A14), Color(0x405C0A14)],
  );
}

/// Fine horizontal brushed-metal streaks (section 3.C).
class _BrushedPainter extends CustomPainter {
  const _BrushedPainter();

  static const double _spacing = 3;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = AsfColors.brushedStreak
      ..strokeWidth = 1;
    for (var y = 1.5; y < size.height; y += _spacing) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), paint);
    }
  }

  @override
  bool shouldRepaint(_BrushedPainter oldDelegate) => false;
}

/// Uppercase title with a metallic vertical gradient and a dark drop shadow.
class _EmbossedTitle extends StatelessWidget {
  const _EmbossedTitle(this.text);

  final String text;

  /// Opaque metallic stops; with [BlendMode.modulate] the white glyphs take
  /// these colors while the black shadow stays black.
  static const LinearGradient _metal = LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: [
      AsfColors.specularWhite,
      AsfColors.textPrimary,
      AsfColors.textMuted,
      AsfColors.textPrimary,
    ],
    stops: [0, 0.45, 0.55, 1],
  );

  @override
  Widget build(BuildContext context) {
    return FittedBox(
      fit: BoxFit.scaleDown,
      child: ShaderMask(
        blendMode: BlendMode.modulate,
        shaderCallback: _metal.createShader,
        child: Text(
          text,
          maxLines: 1,
          softWrap: false,
          style: const TextStyle(
            fontFamily: asfSansFamily,
            fontSize: 18,
            fontWeight: FontWeight.w700,
            letterSpacing: 2.4,
            color: AsfColors.white,
            shadows: AsfShadows.text,
          ),
        ),
      ),
    );
  }
}

/// Brand badge: the transparent ASF mark inside a thin circular chrome ring.
class _BrandBadge extends StatelessWidget {
  const _BrandBadge();

  @override
  Widget build(BuildContext context) {
    return const SizedBox.square(
      key: AeroTopBar.badgeKey,
      dimension: AeroTopBar._keySize,
      child: DecoratedBox(
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          border: Border.fromBorderSide(
            BorderSide(color: AsfColors.specularRim, width: 1.5),
          ),
        ),
        child: Padding(
          padding: EdgeInsets.all(3),
          child: Image(
            image: AssetImage(AeroTopBar.badgeAsset),
            fit: BoxFit.contain,
            semanticLabel: 'ASF',
          ),
        ),
      ),
    );
  }
}

/// Recessed chrome hardware back key; compresses to 0.95 while pressed.
class _BackKey extends StatefulWidget {
  const _BackKey();

  @override
  State<_BackKey> createState() => _BackKeyState();
}

class _BackKeyState extends State<_BackKey> {
  bool _pressed = false;

  void _setPressed(bool value) {
    if (_pressed != value) setState(() => _pressed = value);
  }

  @override
  Widget build(BuildContext context) {
    final tooltip = MaterialLocalizations.of(context).backButtonTooltip;
    return Tooltip(
      message: tooltip,
      excludeFromSemantics: true,
      child: Semantics(
        button: true,
        label: tooltip,
        child: GestureDetector(
          key: AeroTopBar.backKeyKey,
          behavior: HitTestBehavior.opaque,
          onTapDown: (_) => _setPressed(true),
          onTapCancel: () => _setPressed(false),
          onTapUp: (_) => _setPressed(false),
          onTap: () => Navigator.maybePop(context),
          child: AnimatedScale(
            scale: _pressed ? AsfDurations.hardwarePressScale : 1,
            duration: AsfDurations.press,
            child: Container(
              width: AeroTopBar._keySize,
              height: AeroTopBar._keySize,
              decoration: BoxDecoration(
                borderRadius: const BorderRadius.all(Radius.circular(10)),
                gradient: AsfGradients.recessedChrome,
                border: Border.all(
                  color: _pressed
                      ? AsfColors.crimsonHairline
                      : AsfColors.chromeLight,
                ),
                boxShadow: _pressed ? AsfShadows.gelBloom : null,
              ),
              child: Icon(
                Icons.arrow_back_ios_new,
                size: 18,
                color: _pressed
                    ? AsfColors.crimsonPulse
                    : AsfColors.textPrimary,
                shadows: AsfShadows.text,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Status LED pill for the [AeroTopBar.status] slot, e.g. `GPS LOCK`,
/// `MIC LIVE`, `PAUSED` or a live dB readout.
///
/// When [active] the LED glows in [color] with a slow breathing pulse
/// (through the motion budget); otherwise it shows a dim LED and a muted
/// label (idle state).
class AeroStatusLed extends StatelessWidget {
  const AeroStatusLed({
    super.key,
    required this.label,
    this.color = AsfColors.phosphorEmerald,
    this.active = true,
  });

  /// Pill text, shown as given (pass it uppercase).
  final String label;

  /// LED color when [active].
  final Color color;

  /// Lit and breathing (true) or dim idle LED (false).
  final bool active;

  static const double _ledSize = 8;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: AsfGradients.vfdWell,
        borderRadius: const BorderRadius.all(Radius.circular(999)),
        border: Border.all(color: AsfColors.chromeLight),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            AeroRepeatingAnimation(
              duration: AsfDurations.pulse,
              reverse: true,
              restValue: 1,
              curve: Curves.easeInOut,
              enabled: active,
              builder: (context, t, _) => Container(
                width: _ledSize,
                height: _ledSize,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: active
                      ? color.withValues(alpha: 0.55 + 0.45 * t)
                      : color.withValues(alpha: 0.22),
                  boxShadow: active
                      ? [
                          BoxShadow(
                            color: color.withValues(alpha: 0.6 * t),
                            blurRadius: 8,
                          ),
                        ]
                      : null,
                ),
              ),
            ),
            const SizedBox(width: 6),
            Text(
              label,
              maxLines: 1,
              softWrap: false,
              style: TextStyle(
                fontFamily: asfMonoFamily,
                fontSize: 11,
                fontWeight: FontWeight.w700,
                letterSpacing: 1,
                color: active ? AsfColors.textPrimary : AsfColors.textMuted,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
