import 'package:material_ui/material_ui.dart';

import '../asf_theme.dart';
import '../tokens.dart';

/// Monospace telemetry readout: a chrome bezel around a recessed black
/// display showing a glowing [value] with an optional [label].
class LedReadout extends StatelessWidget {
  const LedReadout({
    super.key,
    required this.value,
    this.label,
    this.color = AsfColors.extra,
    this.fontSize = 28,
  });

  final String value;
  final String? label;

  /// LED color; use [AsfColors.accent] for alerts.
  final Color color;
  final double fontSize;

  @override
  Widget build(BuildContext context) {
    final glow = color == AsfColors.accent
        ? AsfShadows.glowAccent.first.color
        : AsfShadows.glowExtra.first.color;
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: AsfGradients.chromeFrame,
        borderRadius: const BorderRadius.all(Radius.circular(12)),
        border: Border.all(color: AsfColors.chromeLight),
      ),
      child: Padding(
        padding: const EdgeInsets.all(3),
        child: DecoratedBox(
          decoration: const BoxDecoration(
            color: AsfColors.main,
            borderRadius: BorderRadius.all(Radius.circular(9)),
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (label != null)
                  Text(
                    label!,
                    style: const TextStyle(
                      fontFamily: asfMonoFamily,
                      fontSize: 11,
                      color: AsfColors.silver,
                    ),
                  ),
                Text(
                  value,
                  style: TextStyle(
                    fontFamily: asfMonoFamily,
                    fontSize: fontSize,
                    fontWeight: FontWeight.w600,
                    color: color,
                    shadows: [Shadow(color: glow, blurRadius: 10)],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
