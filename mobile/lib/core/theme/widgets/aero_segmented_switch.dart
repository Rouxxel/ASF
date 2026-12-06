import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import '../tokens.dart';

/// Segmented hardware switch: a recessed smoked-chrome pill housing holding
/// equal-size keys, exactly one of which is lit (AESTHETIC.md sections 3.B
/// and 7.E).
///
/// Each segment is a `(value, label, icon)` record. The segment whose value
/// equals [value] is drawn as a glowing Crimson Pulse gel pill; the others
/// are recessed dark keys with muted labels. Tapping an inactive segment
/// calls [onChanged] with its value; tapping the active one does nothing.
///
/// By default all segments sit in one row. With [columns] set lower than the
/// segment count they wrap into a grid of equal cells, filled left to right
/// and top to bottom, with the same gap between rows and columns.
///
/// Labels stay on one line and never ellipsize: icon and label scale down
/// together to fit their key. A segment narrower than about 72 dp of content
/// hides its icon to keep room for the label. Semantics expose the switch as
/// a radio group ([semanticsLabel] names the group) with one checked radio
/// per segment.
class AeroSegmentedSwitch<T> extends StatelessWidget {
  const AeroSegmentedSwitch({
    super.key,
    required this.segments,
    required this.value,
    required this.onChanged,
    this.semanticsLabel,
    this.columns,
  }) : assert(segments.length > 0, 'segments must not be empty'),
       assert(columns == null || columns > 0, 'columns must be positive');

  /// `(value, label, icon)` per segment, laid out left to right.
  final List<(T, String, IconData?)> segments;

  /// Currently selected value.
  final T value;

  /// Called with the value of a tapped inactive segment.
  final ValueChanged<T> onChanged;

  /// Optional accessible name of the whole group.
  final String? semanticsLabel;

  /// Segments per row. Null (the default) puts every segment in one row.
  final int? columns;

  /// Key of the tappable segment for [value], for tests and callers.
  static Key segmentKey(Object? value) => ValueKey('aero-segment-$value');

  static const double _inset = 3;
  static const double _gap = 3;

  @override
  Widget build(BuildContext context) {
    final perRow = (columns ?? segments.length).clamp(1, segments.length);
    final rowCount = (segments.length / perRow).ceil();

    return Semantics(
      container: true,
      role: ui.SemanticsRole.radioGroup,
      label: semanticsLabel,
      explicitChildNodes: true,
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.all(
            Radius.circular(rowCount > 1 ? 22 : 999),
          ),
          gradient: const LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [AsfColors.obsidianVoid, AsfColors.chromeDark],
          ),
          border: Border.all(color: AsfColors.chromeLight),
        ),
        child: Padding(
          padding: const EdgeInsets.all(_inset),
          child: LayoutBuilder(
            builder: (context, constraints) {
              final cellWidth =
                  (constraints.maxWidth - _gap * (perRow - 1)) / perRow;
              final showIcons =
                  cellWidth - _SegmentState.horizontalChrome >=
                  _SegmentState.minWidthForIcon;
              return Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  for (var row = 0; row < rowCount; row++) ...[
                    if (row > 0) const SizedBox(height: _gap),
                    IntrinsicHeight(
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          for (var col = 0; col < perRow; col++) ...[
                            if (col > 0) const SizedBox(width: _gap),
                            Expanded(
                              child: _cell(row * perRow + col, showIcons),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ],
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  /// Segment [index], or an empty cell that keeps a short last row aligned.
  Widget _cell(int index, bool showIcon) {
    if (index >= segments.length) return const SizedBox.shrink();
    final (segmentValue, label, icon) = segments[index];
    return _Segment(
      key: segmentKey(segmentValue),
      label: label,
      icon: showIcon ? icon : null,
      active: segmentValue == value,
      onTap: () {
        if (segmentValue != value) onChanged(segmentValue);
      },
    );
  }
}

class _Segment extends StatefulWidget {
  const _Segment({
    super.key,
    required this.label,
    required this.icon,
    required this.active,
    required this.onTap,
  });

  final String label;
  final IconData? icon;
  final bool active;
  final VoidCallback onTap;

  @override
  State<_Segment> createState() => _SegmentState();
}

class _SegmentState extends State<_Segment> {
  /// Content width below which the icon is hidden.
  static const double minWidthForIcon = 72;

  /// Horizontal space a key spends on its border (1 dp) and padding (6 dp)
  /// on each side.
  static const double horizontalChrome = 2 * (1 + 6);

  bool _pressed = false;

  void _setPressed(bool value) {
    if (_pressed != value) setState(() => _pressed = value);
  }

  @override
  Widget build(BuildContext context) {
    const radius = BorderRadius.all(Radius.circular(999));
    final on = widget.active;
    final textColor = on ? AsfColors.textPrimary : AsfColors.textMuted;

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
        color: on ? AsfColors.specularRim : AsfColors.smokedChrome,
      ),
      boxShadow: on
          ? [
              for (final s in AsfShadows.gelBloom)
                BoxShadow(
                  color: s.color,
                  blurRadius: s.blurRadius * (_pressed ? 1.5 : 1),
                ),
            ]
          : const [],
    );

    return Semantics(
      container: true,
      inMutuallyExclusiveGroup: true,
      checked: on,
      label: widget.label,
      onTap: widget.onTap,
      child: ExcludeSemantics(
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapDown: (_) => _setPressed(true),
          onTapUp: (_) => _setPressed(false),
          onTapCancel: () => _setPressed(false),
          onTap: widget.onTap,
          child: AnimatedScale(
            scale: _pressed ? AsfDurations.hardwarePressScale : 1,
            duration: AsfDurations.press,
            child: AnimatedContainer(
              duration: AsfDurations.press,
              constraints: const BoxConstraints(minHeight: 36),
              decoration: decoration,
              child: ClipRRect(
                borderRadius: radius,
                child: CustomPaint(
                  foregroundPainter: _SegmentOverlayPainter(on: on),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 6,
                    ),
                    // Icon and label scale down together instead of
                    // ellipsizing when the key is too small for them.
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (widget.icon != null) ...[
                            Icon(widget.icon, size: 16, color: textColor),
                            const SizedBox(width: 4),
                          ],
                          Text(
                            widget.label,
                            maxLines: 1,
                            softWrap: false,
                            style: Theme.of(context).textTheme.labelLarge
                                ?.copyWith(
                                  color: textColor,
                                  fontWeight: FontWeight.w600,
                                  shadows: AsfShadows.text,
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
    );
  }
}

/// Active: top 48% gel gloss plus a painted inner glow (Flutter has no
/// inset shadow). Inactive: a faint lower-lip highlight of a recessed key.
class _SegmentOverlayPainter extends CustomPainter {
  const _SegmentOverlayPainter({required this.on});

  final bool on;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final rect = Offset.zero & size;
    if (on) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(rect, Radius.circular(size.height / 2)),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 6
          ..color = AsfShadows.gelInnerGlowColor
          ..maskFilter = MaskFilter.blur(
            BlurStyle.normal,
            ui.Shadow.convertRadiusToSigma(AsfShadows.gelInnerGlowBlur / 2),
          ),
      );
      canvas.drawRect(
        Rect.fromLTWH(0, 0, size.width, size.height * 0.48),
        Paint()..shader = AsfGradients.gelGloss.createShader(rect),
      );
    } else {
      final inset = size.height / 2;
      if (size.width <= inset * 2) return;
      canvas.drawLine(
        Offset(inset, size.height - 0.5),
        Offset(size.width - inset, size.height - 0.5),
        Paint()
          ..color = AsfColors.brushedStreak
          ..strokeWidth = 1,
      );
    }
  }

  @override
  bool shouldRepaint(_SegmentOverlayPainter oldDelegate) =>
      oldDelegate.on != on;
}
