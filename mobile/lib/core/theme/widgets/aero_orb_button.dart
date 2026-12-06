import 'dart:math' as math;
import 'dart:ui';

import 'package:material_ui/material_ui.dart';

import '../tokens.dart';

/// The six map actions that have bundled orb base images.
enum AeroOrbAction {
  filters,
  walk,
  pin,
  scan,
  storage,
  settings;

  /// Unlit smoked-obsidian orb base.
  String get offAsset => 'assets/images/orb_off_$name.png';

  /// Illuminated crimson orb base.
  String get onAsset => 'assets/images/orb_on_$name.png';
}

/// Glass orb button (AESTHETIC.md section 7.C).
///
/// Shows the inactive orb base and cross-fades to the active base with a
/// crimson bloom while pressed or while [active] is true. Pressing scales
/// the orb to 0.95. The [label] is drawn on the lower dark part of the orb on
/// a single line and scales down to fit.
///
/// The orb is square with diameter [size]. Tight parent constraints (such as
/// the slots of [AeroOrbDock]) win; loose constraints only cap the size.
/// Inert when [onPressed] is null.
class AeroOrbButton extends StatefulWidget {
  const AeroOrbButton({
    super.key,
    required this.action,
    required this.label,
    this.onPressed,
    this.active = false,
    this.size = defaultSize,
  });

  final AeroOrbAction action;
  final String label;
  final VoidCallback? onPressed;

  /// Keeps the orb lit, e.g. while its feature is running.
  final bool active;

  /// Preferred orb diameter in logical pixels.
  final double size;

  /// Default orb diameter.
  static const double defaultSize = 72;

  @override
  State<AeroOrbButton> createState() => _AeroOrbButtonState();
}

class _AeroOrbButtonState extends State<AeroOrbButton> {
  bool _pressed = false;

  bool get _enabled => widget.onPressed != null;

  @override
  void didUpdateWidget(AeroOrbButton oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!_enabled && _pressed) _pressed = false;
  }

  void _setPressed(bool value) {
    if (_enabled && _pressed != value) setState(() => _pressed = value);
  }

  @override
  Widget build(BuildContext context) {
    final lit = widget.active || _pressed;
    return LayoutBuilder(
      builder: (context, constraints) {
        final size = _resolveSize(constraints);
        return Semantics(
          container: true,
          button: true,
          enabled: _enabled,
          selected: widget.active,
          label: widget.label,
          excludeSemantics: true,
          onTap: widget.onPressed,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTapDown: (_) => _setPressed(true),
            onTapUp: (_) => _setPressed(false),
            onTapCancel: () => _setPressed(false),
            onTap: widget.onPressed,
            child: AnimatedScale(
              scale: _pressed ? AsfDurations.hardwarePressScale : 1,
              duration: AsfDurations.press,
              child: SizedBox.square(
                dimension: size,
                child: _OrbFace(
                  action: widget.action,
                  label: widget.label,
                  lit: lit,
                  size: size,
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  double _resolveSize(BoxConstraints c) {
    final s = c.constrain(Size.square(widget.size));
    return math.min(s.width, s.height);
  }
}

class _OrbFace extends StatelessWidget {
  const _OrbFace({
    required this.action,
    required this.label,
    required this.lit,
    required this.size,
  });

  final AeroOrbAction action;
  final String label;
  final bool lit;
  final double size;

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: [
        // Outer crimson bloom, inset slightly so it hugs the chrome rim.
        Padding(
          padding: EdgeInsets.all(size * 0.06),
          child: AnimatedContainer(
            duration: AsfDurations.orbFade,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              boxShadow: [
                for (final s in AsfShadows.gelBloom)
                  BoxShadow(
                    color: lit ? s.color : s.color.withValues(alpha: 0),
                    blurRadius: s.blurRadius,
                  ),
              ],
            ),
          ),
        ),
        Image.asset(
          action.offAsset,
          key: const ValueKey('aero-orb-off'),
          fit: BoxFit.contain,
          filterQuality: FilterQuality.medium,
          gaplessPlayback: true,
        ),
        AnimatedOpacity(
          key: const ValueKey('aero-orb-on'),
          opacity: lit ? 1 : 0,
          duration: AsfDurations.orbFade,
          child: Image.asset(
            action.onAsset,
            fit: BoxFit.contain,
            filterQuality: FilterQuality.medium,
            gaplessPlayback: true,
          ),
        ),
        // Label on the lower dark band (where the source art had its text).
        Align(
          alignment: const Alignment(0, 0.56),
          child: FractionallySizedBox(
            widthFactor: 0.64,
            heightFactor: 0.16,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                label,
                maxLines: 1,
                softWrap: false,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: AsfColors.textPrimary,
                  fontWeight: FontWeight.w600,
                  fontSize: 14,
                  height: 1,
                  shadows: AsfShadows.text,
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// Floating smoked-glass and chrome tray holding equal-size orbs.
///
/// [Axis.horizontal] lays the orbs out in a row (portrait dock);
/// [Axis.vertical] makes a rail (landscape). Orbs shrink to share the
/// available main-axis length and never exceed [maxOrbSize].
class AeroOrbDock extends StatelessWidget {
  const AeroOrbDock({
    super.key,
    required this.children,
    this.direction = Axis.horizontal,
    this.maxOrbSize = AeroOrbButton.defaultSize,
  });

  final List<AeroOrbButton> children;
  final Axis direction;
  final double maxOrbSize;

  static const double _padding = 8;
  static const double _gap = 6;
  static const double _rim = 1.5;
  static const BorderRadius _radius = BorderRadius.all(Radius.circular(28));
  static const BorderRadius _innerRadius = BorderRadius.all(
    Radius.circular(28 - _rim),
  );

  /// Orb diameter for [count] orbs in [mainExtent] logical pixels.
  static double orbSizeFor({
    required int count,
    required double mainExtent,
    double maxOrbSize = AeroOrbButton.defaultSize,
  }) {
    if (count == 0) return 0;
    if (!mainExtent.isFinite) return maxOrbSize;
    final free = mainExtent - 2 * (_padding + _rim) - _gap * (count - 1);
    return math.max(0, math.min(maxOrbSize, free / count));
  }

  @override
  Widget build(BuildContext context) {
    final horizontal = direction == Axis.horizontal;
    return LayoutBuilder(
      builder: (context, constraints) {
        final extent = horizontal
            ? constraints.maxWidth
            : constraints.maxHeight;
        final size = orbSizeFor(
          count: children.length,
          mainExtent: extent,
          maxOrbSize: maxOrbSize,
        );
        final slots = <Widget>[
          for (var i = 0; i < children.length; i++) ...[
            if (i > 0) SizedBox(width: _gap, height: _gap),
            SizedBox.square(dimension: size, child: children[i]),
          ],
        ];
        return DecoratedBox(
          decoration: const BoxDecoration(
            borderRadius: _radius,
            gradient: AsfGradients.liquidChrome,
            boxShadow: AsfShadows.depth,
          ),
          child: Padding(
            padding: const EdgeInsets.all(_rim),
            child: ClipRRect(
              borderRadius: _innerRadius,
              child: BackdropFilter(
                filter: ImageFilter.blur(
                  sigmaX: AsfGlass.blurSigma,
                  sigmaY: AsfGlass.blurSigma,
                ),
                child: DecoratedBox(
                  decoration: const BoxDecoration(
                    gradient: AsfGradients.glass,
                    border: Border(
                      top: BorderSide(color: AsfColors.specularRim),
                    ),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(_padding),
                    child: Flex(
                      direction: direction,
                      mainAxisSize: MainAxisSize.min,
                      children: slots,
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
