import 'package:material_ui/material_ui.dart';

import '../tokens.dart';

/// Glossy pill button with a gloss overlay on the top 48%, a press
/// compression and an optional slow ambient glow pulse.
///
/// Inert when [onPressed] is null.
class GelButton extends StatefulWidget {
  const GelButton({
    super.key,
    required this.child,
    required this.onPressed,
    this.pulse = false,
    this.padding = const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
  });

  final Widget child;
  final VoidCallback? onPressed;

  /// Breathes the outer glow on a 2.5 s cycle.
  final bool pulse;
  final EdgeInsetsGeometry padding;

  @override
  State<GelButton> createState() => _GelButtonState();
}

class _GelButtonState extends State<GelButton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _pulse = AnimationController(
    vsync: this,
    duration: AsfDurations.pulse,
  );
  bool _pressed = false;

  bool get _enabled => widget.onPressed != null;

  @override
  void initState() {
    super.initState();
    _syncPulse();
  }

  @override
  void didUpdateWidget(GelButton oldWidget) {
    super.didUpdateWidget(oldWidget);
    _syncPulse();
  }

  void _syncPulse() {
    if (widget.pulse && _enabled) {
      if (!_pulse.isAnimating) _pulse.repeat(reverse: true);
    } else {
      _pulse.stop();
    }
  }

  @override
  void dispose() {
    _pulse.dispose();
    super.dispose();
  }

  void _setPressed(bool value) {
    if (_enabled && _pressed != value) setState(() => _pressed = value);
  }

  @override
  Widget build(BuildContext context) {
    const radius = BorderRadius.all(Radius.circular(999));
    final fill = _enabled ? AsfColors.accent : AsfColors.chrome;
    final textColor = _enabled ? AsfColors.text : AsfColors.silver;

    return Semantics(
      button: true,
      enabled: _enabled,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: (_) => _setPressed(true),
        onTapUp: (_) => _setPressed(false),
        onTapCancel: () => _setPressed(false),
        onTap: widget.onPressed,
        child: AnimatedScale(
          scale: _pressed ? AsfDurations.pressScale : 1,
          duration: AsfDurations.press,
          child: AnimatedBuilder(
            animation: _pulse,
            builder: (context, child) {
              final glow = _enabled
                  ? (widget.pulse ? 0.3 + 0.7 * _pulse.value : 1.0)
                  : 0.0;
              return DecoratedBox(
                decoration: BoxDecoration(
                  borderRadius: radius,
                  boxShadow: [
                    for (final s in AsfShadows.glowAccent)
                      BoxShadow(
                        color: s.color.withValues(alpha: s.color.a * glow),
                        blurRadius: s.blurRadius * (_pressed ? 1.5 : 1),
                      ),
                  ],
                ),
                child: child,
              );
            },
            child: DecoratedBox(
              decoration: BoxDecoration(
                borderRadius: radius,
                color: fill,
                border: Border.all(color: AsfColors.glassBorderTop),
              ),
              child: ClipRRect(
                borderRadius: radius,
                child: Stack(
                  children: [
                    Positioned.fill(
                      child: Align(
                        alignment: Alignment.topCenter,
                        child: FractionallySizedBox(
                          heightFactor: 0.48,
                          widthFactor: 1,
                          child: IgnorePointer(
                            child: DecoratedBox(
                              decoration: BoxDecoration(
                                gradient: _enabled
                                    ? AsfGradients.gloss
                                    : const LinearGradient(
                                        begin: Alignment.topCenter,
                                        end: Alignment.bottomCenter,
                                        colors: [
                                          Color(0x1AFFFFFF),
                                          Color(0x00FFFFFF),
                                        ],
                                      ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                    Padding(
                      padding: widget.padding,
                      child: Center(
                        widthFactor: 1,
                        heightFactor: 1,
                        child: DefaultTextStyle.merge(
                          style: TextStyle(
                            color: textColor,
                            fontWeight: FontWeight.w600,
                            shadows: AsfShadows.text,
                          ),
                          child: IconTheme.merge(
                            data: IconThemeData(color: textColor),
                            child: widget.child,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
