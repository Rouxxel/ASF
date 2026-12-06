import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import '../tokens.dart';

/// Chip / toggle pill (AESTHETIC.md section 7.E): a recessed smoked-chrome
/// pill when off and a glowing Crimson Pulse gel pill when on.
///
/// Tapping calls [onChanged] with the inverted [value]. Inert (and dimmed)
/// when [onChanged] is null. The [label] stays on one line and ellipsizes
/// when space runs out.
class AeroToggle extends StatefulWidget {
  const AeroToggle({
    super.key,
    required this.value,
    required this.onChanged,
    required this.label,
    this.icon,
  });

  final bool value;
  final ValueChanged<bool>? onChanged;
  final String label;
  final IconData? icon;

  @override
  State<AeroToggle> createState() => _AeroToggleState();
}

class _AeroToggleState extends State<AeroToggle> {
  bool _pressed = false;

  bool get _enabled => widget.onChanged != null;

  void _setPressed(bool value) {
    if (_enabled && _pressed != value) setState(() => _pressed = value);
  }

  void _toggle() => widget.onChanged?.call(!widget.value);

  @override
  Widget build(BuildContext context) {
    const radius = BorderRadius.all(Radius.circular(999));
    final on = widget.value;
    final textColor = !_enabled
        ? AsfColors.chromeLight
        : on
        ? AsfColors.textPrimary
        : AsfColors.textMuted;
    final glow = on && _enabled;

    final decoration = BoxDecoration(
      borderRadius: radius,
      gradient: on
          ? const LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                AsfColors.crimsonPulse,
                AsfColors.crimsonPulse,
                AsfColors.bloodLacquer,
              ],
              stops: [0.0, 0.55, 1.0],
            )
          : AsfGradients.recessedChrome,
      border: Border.all(
        color: on ? AsfColors.specularRim : AsfColors.chromeLight,
      ),
      boxShadow: glow
          ? [
              for (final s in AsfShadows.gelBloom)
                BoxShadow(
                  color: s.color,
                  blurRadius: s.blurRadius * (_pressed ? 1.5 : 1),
                ),
            ]
          : const [],
    );

    final label = Text(
      widget.label,
      maxLines: 1,
      softWrap: false,
      overflow: TextOverflow.ellipsis,
      style: Theme.of(context).textTheme.labelLarge?.copyWith(
        color: textColor,
        fontWeight: FontWeight.w600,
        shadows: AsfShadows.text,
      ),
    );

    return MergeSemantics(
      child: Semantics(
        button: true,
        toggled: on,
        enabled: _enabled,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapDown: (_) => _setPressed(true),
          onTapUp: (_) => _setPressed(false),
          onTapCancel: () => _setPressed(false),
          onTap: _enabled ? _toggle : null,
          child: AnimatedScale(
            scale: _pressed ? AsfDurations.pressScale : 1,
            duration: AsfDurations.press,
            child: AnimatedContainer(
              duration: AsfDurations.press,
              constraints: const BoxConstraints(minHeight: 40),
              decoration: decoration,
              child: ClipRRect(
                borderRadius: radius,
                child: CustomPaint(
                  foregroundPainter: _GelOverlayPainter(on: on, glow: glow),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 8,
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        if (widget.icon != null) ...[
                          Icon(widget.icon, size: 16, color: textColor),
                          const SizedBox(width: 6),
                        ],
                        Flexible(child: label),
                      ],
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

/// Gloss over the top 48% and, when [glow] is set, a painted inner glow
/// (Flutter has no inset shadow).
class _GelOverlayPainter extends CustomPainter {
  const _GelOverlayPainter({required this.on, required this.glow});

  final bool on;
  final bool glow;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final rect = Offset.zero & size;
    final rrect = RRect.fromRectAndRadius(
      rect,
      Radius.circular(size.height / 2),
    );
    if (glow) {
      canvas.drawRRect(
        rrect,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 6
          ..color = AsfShadows.gelInnerGlowColor
          ..maskFilter = MaskFilter.blur(
            BlurStyle.normal,
            ui.Shadow.convertRadiusToSigma(AsfShadows.gelInnerGlowBlur / 2),
          ),
      );
    }
    final glossRect = Rect.fromLTWH(0, 0, size.width, size.height * 0.48);
    if (on) {
      canvas.drawRect(
        glossRect,
        Paint()..shader = AsfGradients.gelGloss.createShader(rect),
      );
    } else {
      // Recessed: light catches the lower lip instead of a top gloss.
      canvas.drawLine(
        Offset(size.height / 2, size.height - 0.5),
        Offset(size.width - size.height / 2, size.height - 0.5),
        Paint()
          ..color = AsfColors.brushedStreak
          ..strokeWidth = 1,
      );
    }
  }

  @override
  bool shouldRepaint(_GelOverlayPainter oldDelegate) =>
      oldDelegate.on != on || oldDelegate.glow != glow;
}
