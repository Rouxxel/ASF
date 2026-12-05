import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/theme/asf_theme.dart';
import '../../../core/theme/tokens.dart';
import '../../../core/theme/widgets/led_readout.dart';
import '../../map/domain/db_color_scale.dart';
import '../data/audio_providers.dart';
import '../domain/rolling_db_window.dart';

/// Windowed Leq/min/max from the running audio service.
///
/// The widget only reads the stream; starting and stopping measurement is the
/// responsibility of the walk controller.
final liveDbStatsProvider = StreamProvider<DbStats>(
  (ref) => ref.watch(audioLevelServiceProvider).stats,
);

/// Live sound level meter: current Leq in an LED readout colored by its dB
/// band, with the window minimum and maximum beneath it.
class LiveMeter extends ConsumerWidget {
  const LiveMeter({super.key});

  /// Shown in place of a value before the first sample arrives.
  static const String placeholder = '--';

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final stats = ref.watch(liveDbStatsProvider).asData?.value;
    final color = stats == null
        ? AsfColors.silver
        : DbColorScale.colorFor(stats.leq);

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        LedReadout(
          label: 'LEQ dB',
          value: stats == null ? placeholder : _format(stats.leq),
          color: color,
          fontSize: 48,
        ),
        const SizedBox(height: 8),
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            _MinMax(
              label: 'MIN',
              value: stats == null ? placeholder : _format(stats.min),
            ),
            const SizedBox(width: 16),
            _MinMax(
              label: 'MAX',
              value: stats == null ? placeholder : _format(stats.max),
            ),
          ],
        ),
      ],
    );
  }

  static String _format(double db) => db.round().toString();
}

class _MinMax extends StatelessWidget {
  const _MinMax({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Text(
      '$label $value',
      style: const TextStyle(
        fontFamily: asfMonoFamily,
        fontSize: 12,
        color: AsfColors.silver,
      ),
    );
  }
}
