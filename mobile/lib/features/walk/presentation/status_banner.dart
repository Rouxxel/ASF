import 'package:material_ui/material_ui.dart';

import '../../../core/theme/tokens.dart';
import '../../../core/theme/widgets/glass_panel.dart';
import 'walk_controller.dart';

/// Consecutive rejected readings before the weak GPS warning appears.
const int kWeakGpsRejections = 3;

/// Warning banner for the walk screen: low battery pause or weak GPS signal.
/// Renders nothing when neither applies.
class StatusBanner extends StatelessWidget {
  const StatusBanner({super.key, required this.walk});

  final WalkState walk;

  /// The message to show, or null when there is nothing to warn about.
  String? get message {
    if (walk.status == WalkStatus.pausedLowBattery) {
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
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: GlassPanel(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: Row(
          children: [
            const Icon(Icons.warning_amber_rounded, color: AsfColors.accent),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                text,
                style: const TextStyle(
                  color: AsfColors.text,
                  fontWeight: FontWeight.w600,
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
