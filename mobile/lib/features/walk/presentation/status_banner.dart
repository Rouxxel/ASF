import 'package:material_ui/material_ui.dart';

import '../../../core/theme/tokens.dart';
import '../../../core/theme/widgets/glass_panel.dart';
import 'walk_controller.dart';

/// Consecutive rejected readings before the weak GPS warning appears.
const int kWeakGpsRejections = 3;

/// Warning strip for the walk screen: low battery pause or weak GPS signal,
/// drawn as a slim smoked-glass strip above the deck (AESTHETIC.md 7.D.7).
/// Renders nothing when neither applies.
class StatusBanner extends StatelessWidget {
  const StatusBanner({super.key, required this.walk});

  final WalkState walk;

  bool get _lowBattery => walk.status == WalkStatus.pausedLowBattery;

  /// The message to show, or null when there is nothing to warn about.
  String? get message {
    if (_lowBattery) {
      return 'Paused: battery below $kLowBatteryPercent%';
    }
    if (walk.consecutiveRejected >= kWeakGpsRejections) {
      return 'Weak GPS signal';
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final text = message;
    if (text == null) return const SizedBox.shrink();
    final color = _lowBattery ? AsfColors.crimsonPulse : AsfColors.amberPeak;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: GlassPanel(
        borderRadius: const BorderRadius.all(Radius.circular(10)),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        child: Row(
          children: [
            Icon(
              _lowBattery ? Icons.battery_alert : Icons.gps_not_fixed,
              size: 18,
              color: color,
              shadows: AsfShadows.vfdGlow(color),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                text,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: AsfColors.textPrimary,
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  letterSpacing: 0.3,
                  shadows: AsfShadows.text,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
