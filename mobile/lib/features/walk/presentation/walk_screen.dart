import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/theme/asf_theme.dart';
import '../../../core/theme/tokens.dart';
import '../../../core/theme/widgets/gel_button.dart';
import '../../../core/theme/widgets/glass_panel.dart';
import '../../../core/theme/widgets/led_readout.dart';
import '../../sensing/presentation/live_meter.dart';
import 'status_banner.dart';
import 'walk_controller.dart';

/// Records a walk: live meter, saved/rejected counts, elapsed time and a
/// Start/Stop button.
class WalkScreen extends ConsumerWidget {
  const WalkScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final walk = ref.watch(walkControllerProvider);
    final controller = ref.read(walkControllerProvider.notifier);
    final error = walk.error;

    return Scaffold(
      appBar: AppBar(title: const Text('Walk')),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              StatusBanner(walk: walk),
              GlassPanel(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const LiveMeter(),
                    const SizedBox(height: 16),
                    _ElapsedTime(
                      startedAt: walk.startedAt,
                      running: walk.isActive,
                    ),
                    const SizedBox(height: 16),
                    Row(
                      children: [
                        Expanded(
                          child: LedReadout(
                            label: 'SAVED',
                            value: '${walk.saved}',
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: LedReadout(
                            label: 'REJECTED',
                            value: '${walk.rejected}',
                            color: AsfColors.accent,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              if (error != null) ...[
                const SizedBox(height: 16),
                Text(
                  _errorMessage(error),
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: AsfColors.accent),
                ),
              ],
              const SizedBox(height: 24),
              Center(
                child: GelButton(
                  onPressed: walk.isActive ? controller.stop : controller.start,
                  child: Text(walk.isActive ? 'Stop' : 'Start'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  static String _errorMessage(WalkError error) => switch (error) {
    WalkError.microphoneUnavailable => 'The microphone is unavailable.',
    WalkError.locationUnavailable => 'Could not get your location.',
    WalkError.permissionDenied =>
      'Microphone and location permissions are required.',
    WalkError.storageFailed => 'Could not save readings. The walk stopped.',
  };
}

/// Elapsed walk time as HH:MM:SS, refreshed every second while [running].
/// Time comes from [walkClockProvider], so tests can control it.
class _ElapsedTime extends ConsumerStatefulWidget {
  const _ElapsedTime({required this.startedAt, required this.running});

  final DateTime? startedAt;
  final bool running;

  @override
  ConsumerState<_ElapsedTime> createState() => _ElapsedTimeState();
}

class _ElapsedTimeState extends ConsumerState<_ElapsedTime> {
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _syncTimer();
  }

  @override
  void didUpdateWidget(_ElapsedTime oldWidget) {
    super.didUpdateWidget(oldWidget);
    _syncTimer();
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  void _syncTimer() {
    if (widget.running && widget.startedAt != null) {
      _timer ??= Timer.periodic(
        const Duration(seconds: 1),
        (_) => setState(() {}),
      );
    } else {
      _timer?.cancel();
      _timer = null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final startedAt = widget.startedAt;
    final elapsed = widget.running && startedAt != null
        ? ref.read(walkClockProvider)().difference(startedAt)
        : Duration.zero;
    return Text(
      formatElapsed(elapsed),
      style: const TextStyle(
        fontFamily: asfMonoFamily,
        fontSize: 24,
        fontWeight: FontWeight.w600,
        color: AsfColors.text,
      ),
    );
  }
}

/// Formats [d] as HH:MM:SS; negative durations show as zero.
String formatElapsed(Duration d) {
  final total = d.isNegative ? 0 : d.inSeconds;
  String two(int n) => n.toString().padLeft(2, '0');
  return '${two(total ~/ 3600)}:${two(total % 3600 ~/ 60)}:${two(total % 60)}';
}
