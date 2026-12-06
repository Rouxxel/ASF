import 'package:material_ui/material_ui.dart';

import '../asf_theme.dart';
import '../tokens.dart';

/// Rectangular hardware transport key with an LED-backlit [icon] and
/// [label] caption (AESTHETIC.md sections 6 and 7.D).
///
/// The key depresses to [AsfDurations.hardwarePressScale] while held and its
/// inner glow intensifies. When [active] is true the status LED strip and the
/// backlight are lit in [ledColor] with a soft bloom; otherwise they are dim.
/// The key is inert and greyed when [onPressed] is null.
class AeroHardwareKey extends StatefulWidget {
  const AeroHardwareKey({
    super.key,
    required this.icon,
    required this.label,
    required this.onPressed,
    this.active = false,
    this.ledColor = AsfColors.crimsonPulse,
  });

  /// Backlit icon, e.g. `Icons.play_arrow`.
  final IconData icon;

  /// Single-line caption under the icon, e.g. `START`.
  final String label;

  /// Called on tap; null makes the key inert.
  final VoidCallback? onPressed;

  /// Lights the LED strip and the backlight.
  final bool active;

  /// LED and backlight color.
  final Color ledColor;

  @override
  State<AeroHardwareKey> createState() => _AeroHardwareKeyState();
}

class _AeroHardwareKeyState extends State<AeroHardwareKey> {
  static const _radius = BorderRadius.all(Radius.circular(8));
  static const _innerRadius = BorderRadius.all(Radius.circular(6));

  bool _pressed = false;

  bool get _enabled => widget.onPressed != null;

  void _setPressed(bool value) {
    if (_enabled && _pressed != value) setState(() => _pressed = value);
  }

  @override
  void didUpdateWidget(AeroHardwareKey oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!_enabled) _pressed = false;
  }

  /// Backlight color for the icon and caption in the current state.
  Color get _backlight {
    if (!_enabled) return AsfColors.textMuted.withValues(alpha: 0.35);
    if (widget.active || _pressed) return widget.ledColor;
    return widget.ledColor.withValues(alpha: 0.45);
  }

  @override
  Widget build(BuildContext context) {
    final lit = _enabled && widget.active;
    final backlight = _backlight;
    final glyphGlow = lit || _pressed
        ? AsfShadows.vfdGlow(widget.ledColor)
        : AsfShadows.text;

    return Semantics(
      button: true,
      enabled: _enabled,
      selected: widget.active,
      label: widget.label,
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: (_) => _setPressed(true),
        onTapUp: (_) => _setPressed(false),
        onTapCancel: () => _setPressed(false),
        onTap: widget.onPressed,
        child: AnimatedScale(
          scale: _pressed ? AsfDurations.hardwarePressScale : 1,
          duration: AsfDurations.press,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minWidth: 56, minHeight: 48),
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: AsfGradients.liquidChrome,
                borderRadius: _radius,
                border: Border.all(color: AsfColors.chromeLight),
                boxShadow: [
                  BoxShadow(
                    color: AsfColors.black.withValues(alpha: 0.8),
                    offset: Offset(0, _pressed ? 1 : 4),
                    blurRadius: _pressed ? 3 : 8,
                  ),
                  if (lit)
                    for (final s in AsfShadows.gelBloom)
                      BoxShadow(
                        color: widget.ledColor.withValues(alpha: s.color.a),
                        blurRadius: s.blurRadius * (_pressed ? 1.4 : 1),
                      ),
                ],
              ),
              child: Padding(
                padding: const EdgeInsets.all(2),
                child: ClipRRect(
                  borderRadius: _innerRadius,
                  child: CustomPaint(
                    painter: _KeyFacePainter(
                      pressed: _pressed,
                      glowColor: _enabled ? widget.ledColor : null,
                      glowStrength: _pressed ? 1 : (lit ? 0.55 : 0),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(8, 5, 8, 6),
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            _Led(color: widget.ledColor, lit: lit),
                            const SizedBox(height: 4),
                            Icon(
                              widget.icon,
                              size: 22,
                              color: backlight,
                              shadows: glyphGlow,
                            ),
                            const SizedBox(height: 2),
                            Text(
                              widget.label,
                              maxLines: 1,
                              softWrap: false,
                              style: TextStyle(
                                fontFamily: asfMonoFamily,
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                                letterSpacing: 1.1,
                                color: backlight,
                                shadows: glyphGlow,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Small LED strip at the top of the key face.
class _Led extends StatelessWidget {
  const _Led({required this.color, required this.lit});

  final Color color;
  final bool lit;

  @override
  Widget build(BuildContext context) {
    return AnimatedContainer(
      key: const ValueKey('aeroHardwareKeyLed'),
      duration: AsfDurations.press,
      width: 18,
      height: 3,
      decoration: BoxDecoration(
        borderRadius: const BorderRadius.all(Radius.circular(2)),
        color: lit ? color : AsfColors.chromeDark,
        border: Border.all(
          color: lit ? color.withValues(alpha: 0.6) : AsfColors.chromeMid,
          width: 0.5,
        ),
        boxShadow: lit
            ? [BoxShadow(color: color.withValues(alpha: 0.7), blurRadius: 6)]
            : const [],
      ),
    );
  }
}

/// Paints the key face: recessed chrome when pressed, liquid chrome with a
/// top gloss otherwise, plus an inset glow (Flutter has no inset shadow).
class _KeyFacePainter extends CustomPainter {
  const _KeyFacePainter({
    required this.pressed,
    required this.glowColor,
    required this.glowStrength,
  });

  final bool pressed;
  final Color? glowColor;
  final double glowStrength;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final face = pressed
        ? AsfGradients.recessedChrome
        : AsfGradients.chromeFrame;
    canvas.drawRect(rect, Paint()..shader = face.createShader(rect));

    if (!pressed) {
      final gloss = Rect.fromLTWH(0, 0, size.width, size.height * 0.48);
      canvas.drawRect(
        gloss,
        Paint()
          ..shader = const LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [AsfColors.innerHighlight, AsfColors.glossBottom],
          ).createShader(gloss),
      );
    }

    canvas.drawLine(
      Offset.zero,
      Offset(size.width, 0),
      Paint()
        ..color = pressed ? AsfColors.black : AsfColors.specularRim
        ..strokeWidth = 1,
    );

    final color = glowColor;
    if (color != null && glowStrength > 0) {
      canvas.drawRect(
        rect.deflate(1),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = AsfShadows.gelInnerGlowBlur / 2
          ..color = color.withValues(
            alpha: AsfShadows.gelInnerGlowColor.a * glowStrength,
          )
          ..maskFilter = const MaskFilter.blur(
            BlurStyle.normal,
            AsfShadows.gelInnerGlowBlur / 2,
          ),
      );
    }
  }

  @override
  bool shouldRepaint(_KeyFacePainter oldDelegate) =>
      oldDelegate.pressed != pressed ||
      oldDelegate.glowColor != glowColor ||
      oldDelegate.glowStrength != glowStrength;
}
