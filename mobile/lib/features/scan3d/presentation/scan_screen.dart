import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/router/app_router.dart';
import '../../../core/theme/asf_theme.dart';
import '../../../core/theme/tokens.dart';
import '../../../core/theme/widgets/gel_button.dart';
import '../../../core/theme/widgets/glass_panel.dart';
import '../../sensing/presentation/live_meter.dart';
import 'scan_controller.dart';

/// Records a 3D scan of the current spot, or points to the Photo + 2D
/// Acoustic Pin fallback when the device cannot scan.
class ScanScreen extends ConsumerWidget {
  const ScanScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scan = ref.watch(scanControllerProvider);
    final controller = ref.read(scanControllerProvider.notifier);

    return Scaffold(
      appBar: AppBar(title: const Text('3D scan')),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: GlassPanel(
            child: switch (scan.status) {
              ScanStatus.checkingSupport => const _Message(
                text: 'Checking whether this device can scan in 3D...',
                busy: true,
              ),
              ScanStatus.unsupported => _Unsupported(
                onOpenPin: () => context.go(AppRoutes.quickPin),
              ),
              ScanStatus.ready => _Ready(onStart: controller.start),
              ScanStatus.scanning => _Scanning(
                scan: scan,
                onStop: () => _stop(context, controller),
              ),
              ScanStatus.finalizing => const _Message(
                text: 'Saving your scan...',
                busy: true,
              ),
              ScanStatus.saved => _Saved(
                lowBattery: scan.lowBatteryStop,
                onOpenMap: () => context.go(AppRoutes.map),
              ),
              ScanStatus.failed => _Failed(
                failure: scan.failure,
                onRetry: controller.reset,
              ),
            },
          ),
        ),
      ),
    );
  }

  Future<void> _stop(BuildContext context, ScanController controller) async {
    final result = await controller.stop();
    if (result != ScanStopResult.needsDiscardConfirmation) return;
    if (!context.mounted) return;
    final discard = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Discard this scan?'),
        content: Text(
          'A scan shorter than '
          '${kMinScanDuration.inSeconds} seconds is not saved. '
          'Discard it or keep scanning.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Keep scanning'),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Discard'),
          ),
        ],
      ),
    );
    if (discard == true) await controller.discard();
  }
}

class _Message extends StatelessWidget {
  const _Message({required this.text, this.busy = false});

  final String text;
  final bool busy;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (busy)
          const Padding(
            padding: EdgeInsets.only(bottom: 16),
            child: Center(child: CircularProgressIndicator()),
          ),
        Text(text, textAlign: TextAlign.center),
      ],
    );
  }
}

class _Ready extends StatelessWidget {
  const _Ready({required this.onStart});

  final VoidCallback onStart;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Hold the phone steady and walk slowly around the spot. A scan '
          'lasts up to ${kMaxScanDuration.inSeconds} seconds and needs at '
          'least ${kMinScanDuration.inSeconds} seconds to be saved.',
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 16),
        GelButton(onPressed: onStart, child: const Text('Scan Spot')),
      ],
    );
  }
}

class _Unsupported extends StatelessWidget {
  const _Unsupported({required this.onOpenPin});

  final VoidCallback onOpenPin;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text(
          '3D scanning needs a device with ARCore and a depth sensor. '
          'This device does not support it. You can still save the spot '
          'with a photo and a 2D acoustic pin.',
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 16),
        const GelButton(onPressed: null, child: Text('Scan Spot')),
        const SizedBox(height: 12),
        GelButton(
          onPressed: onOpenPin,
          child: const Text('Photo + 2D Acoustic Pin'),
        ),
      ],
    );
  }
}

class _Scanning extends StatelessWidget {
  const _Scanning({required this.scan, required this.onStop});

  final ScanState scan;
  final VoidCallback onStop;

  @override
  Widget build(BuildContext context) {
    final total = kMaxScanDuration.inMilliseconds;
    final remaining = scan.remaining.inMilliseconds.clamp(0, total);
    final seconds = (remaining / 1000).ceil();

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Center(
          child: SizedBox(
            width: 160,
            height: 160,
            child: CustomPaint(
              painter: CountdownRingPainter(fraction: remaining / total),
              child: Center(
                child: Text(
                  '${seconds}s',
                  style: const TextStyle(
                    fontFamily: asfMonoFamily,
                    fontSize: 32,
                    color: AsfColors.text,
                  ),
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: 16),
        const Center(child: LiveMeter()),
        const SizedBox(height: 12),
        Text(
          '${scan.pointCount} points',
          textAlign: TextAlign.center,
          style: const TextStyle(
            fontFamily: asfMonoFamily,
            color: AsfColors.silver,
          ),
        ),
        const SizedBox(height: 16),
        GelButton(onPressed: onStop, child: const Text('Stop')),
      ],
    );
  }
}

/// Determinate ring showing the share of scan time still left.
class CountdownRingPainter extends CustomPainter {
  const CountdownRingPainter({required this.fraction});

  /// Remaining share of the scan, 0 to 1.
  final double fraction;

  static const double _stroke = 10;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final arcRect = rect.deflate(_stroke / 2);
    final track = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = _stroke
      ..color = AsfColors.chrome;
    final arc = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = _stroke
      ..color = AsfColors.accent;
    canvas.drawArc(arcRect, 0, 2 * math.pi, false, track);
    canvas.drawArc(
      arcRect,
      -math.pi / 2,
      2 * math.pi * fraction.clamp(0.0, 1.0),
      false,
      arc,
    );
  }

  @override
  bool shouldRepaint(CountdownRingPainter oldDelegate) =>
      oldDelegate.fraction != fraction;
}

class _Saved extends StatelessWidget {
  const _Saved({required this.lowBattery, required this.onOpenMap});

  final bool lowBattery;
  final VoidCallback onOpenMap;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text('Scan saved', textAlign: TextAlign.center),
        if (lowBattery) ...[
          const SizedBox(height: 8),
          const Text(
            'The scan ended early because the battery is low.',
            textAlign: TextAlign.center,
          ),
        ],
        const SizedBox(height: 16),
        GelButton(onPressed: onOpenMap, child: const Text('Show on map')),
      ],
    );
  }
}

class _Failed extends StatelessWidget {
  const _Failed({required this.failure, required this.onRetry});

  final ScanFailure? failure;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(failureMessage(failure), textAlign: TextAlign.center),
        const SizedBox(height: 16),
        GelButton(onPressed: onRetry, child: const Text('Retry')),
      ],
    );
  }
}

/// User-facing text for a scan failure.
String failureMessage(ScanFailure? failure) => switch (failure) {
  ScanFailure.cameraPermissionDenied =>
    'Camera access is needed to scan. Allow it in the system settings.',
  ScanFailure.microphoneUnavailable =>
    'The microphone could not be started, so sound levels cannot be '
        'recorded.',
  ScanFailure.locationUnavailable =>
    'No location fix yet. Move to an open area and try again.',
  ScanFailure.weakGps =>
    'The GPS signal is too weak to place the scan. Wait for a better fix.',
  ScanFailure.lowBattery =>
    'The battery is too low to scan. Charge the phone and try again.',
  ScanFailure.channelError =>
    'The 3D scanner stopped unexpectedly. Nothing was saved.',
  ScanFailure.storageFailed => 'The scan could not be saved to this device.',
  null => 'The scan failed.',
};
