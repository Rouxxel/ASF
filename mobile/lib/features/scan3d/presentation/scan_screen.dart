import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/router/app_router.dart';
import '../../../core/theme/asf_theme.dart';
import '../../../core/theme/tokens.dart';
import '../../../core/theme/widgets/aero_background.dart';
import '../../../core/theme/widgets/aero_hardware_key.dart';
import '../../../core/theme/widgets/aero_lcd_display.dart';
import '../../../core/theme/widgets/aero_top_bar.dart';
import '../../../core/theme/widgets/gel_button.dart';
import '../../../core/theme/widgets/glass_panel.dart';
import '../../map/domain/db_color_scale.dart';
import 'scan_controller.dart';

/// Records a 3D scan of the current spot, or points to the Photo + 2D
/// Acoustic Pin fallback when the device cannot scan.
///
/// When the screen opens on a finished (saved or failed) scan from an
/// earlier visit, it resets the controller so a new scan can start.
class ScanScreen extends ConsumerStatefulWidget {
  const ScanScreen({super.key});

  /// Header title (shown uppercase).
  static const String title = 'Spot scanner';

  /// Caption of the hardware key that starts a scan.
  static const String scanLabel = 'SCAN SPOT';

  /// Caption of the hardware key that stops a scan.
  static const String stopLabel = 'STOP';

  @override
  ConsumerState<ScanScreen> createState() => _ScanScreenState();
}

class _ScanScreenState extends ConsumerState<ScanScreen> {
  /// True from opening on a finished scan until the reset has run. While
  /// set, the finished state is shown as ready so it never flashes.
  bool _resetPending = false;

  static bool _isFinished(ScanStatus status) =>
      status == ScanStatus.saved || status == ScanStatus.failed;

  @override
  void initState() {
    super.initState();
    if (_isFinished(ref.read(scanControllerProvider).status)) {
      _resetPending = true;
      // Providers cannot change while the tree builds; reset right after.
      Future.microtask(() {
        if (!mounted) return;
        ref.read(scanControllerProvider.notifier).reset();
        setState(() => _resetPending = false);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final scan = ref.watch(scanControllerProvider);
    final controller = ref.read(scanControllerProvider.notifier);
    final status = _resetPending && _isFinished(scan.status)
        ? ScanStatus.ready
        : scan.status;

    return Scaffold(
      appBar: AeroTopBar(
        title: ScanScreen.title,
        status: _StatusLed(status: status),
      ),
      body: AeroBackground(
        child: SafeArea(
          top: false,
          child: LayoutBuilder(
            builder: (context, constraints) => SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  minHeight: math.max(0, constraints.maxHeight - 32),
                ),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 560),
                    child: GlassPanel(
                      child: switch (status) {
                        ScanStatus.checkingSupport => const _Message(
                          text:
                              'Checking whether this device can scan in 3D...',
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
              ),
            ),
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

/// Header status pill: lit `SCANNING` while recording, `SAVING` while the
/// scan is written, otherwise a dim `STANDBY` LED.
class _StatusLed extends StatelessWidget {
  const _StatusLed({required this.status});

  final ScanStatus status;

  @override
  Widget build(BuildContext context) => switch (status) {
    ScanStatus.scanning => const AeroStatusLed(
      label: 'SCANNING',
      color: AsfColors.crimsonPulse,
    ),
    ScanStatus.finalizing => const AeroStatusLed(
      label: 'SAVING',
      color: AsfColors.amberPeak,
    ),
    _ => const AeroStatusLed(label: 'STANDBY', active: false),
  };
}

/// Body text for the glass panels.
class _PanelText extends StatelessWidget {
  const _PanelText(this.text, {this.emphasis = false});

  final String text;
  final bool emphasis;

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      textAlign: TextAlign.center,
      style: TextStyle(
        fontFamily: asfSansFamily,
        fontSize: emphasis ? 18 : 14,
        fontWeight: emphasis ? FontWeight.w700 : FontWeight.w400,
        height: 1.4,
        color: emphasis ? AsfColors.textPrimary : AsfColors.textMuted,
        shadows: AsfShadows.text,
      ),
    );
  }
}

/// Single-line gel button caption that scales down instead of wrapping.
class _GelLabel extends StatelessWidget {
  const _GelLabel(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return FittedBox(
      fit: BoxFit.scaleDown,
      child: Text(text, maxLines: 1, softWrap: false),
    );
  }
}

/// Hardware key of a fixed comfortable width, centered in its panel.
class _Key extends StatelessWidget {
  const _Key({
    required this.icon,
    required this.label,
    required this.onPressed,
    this.active = false,
  });

  final IconData icon;
  final String label;
  final VoidCallback? onPressed;
  final bool active;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: SizedBox(
        width: 136,
        child: AeroHardwareKey(
          icon: icon,
          label: label,
          onPressed: onPressed,
          active: active,
        ),
      ),
    );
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
            child: Center(
              child: CircularProgressIndicator(color: AsfColors.crimsonPulse),
            ),
          ),
        _PanelText(text),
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
        _PanelText(
          'Hold the phone steady and walk slowly around the spot. A scan '
          'lasts up to ${kMaxScanDuration.inSeconds} seconds and needs at '
          'least ${kMinScanDuration.inSeconds} seconds to be saved.',
        ),
        const SizedBox(height: 16),
        _Key(
          icon: Icons.view_in_ar,
          label: ScanScreen.scanLabel,
          onPressed: onStart,
          active: true,
        ),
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
        const _PanelText(
          '3D scanning needs a device with ARCore and a depth sensor. '
          'This device does not support it. You can still save the spot '
          'with a photo and a 2D acoustic pin.',
        ),
        const SizedBox(height: 16),
        const _Key(
          icon: Icons.view_in_ar,
          label: ScanScreen.scanLabel,
          onPressed: null,
        ),
        const SizedBox(height: 12),
        GelButton(
          onPressed: onOpenPin,
          child: const _GelLabel('Photo + 2D Acoustic Pin'),
        ),
      ],
    );
  }
}

class _Scanning extends StatelessWidget {
  const _Scanning({required this.scan, required this.onStop});

  final ScanState scan;
  final VoidCallback onStop;

  /// Panels at least this wide put the ring beside the readouts.
  static const double _sideBySideWidth = 440;

  static const double _ringSize = 160;

  @override
  Widget build(BuildContext context) {
    final total = kMaxScanDuration.inMilliseconds;
    final remaining = scan.remaining.inMilliseconds.clamp(0, total);
    final seconds = (remaining / 1000).ceil();
    final db = scan.currentDb;

    final ring = SizedBox.square(
      dimension: _ringSize,
      child: CustomPaint(
        painter: CountdownRingPainter(fraction: remaining / total),
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(36),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                '${seconds}s',
                maxLines: 1,
                softWrap: false,
                style: TextStyle(
                  fontFamily: asfMonoFamily,
                  fontSize: 32,
                  fontWeight: FontWeight.w600,
                  fontFeatures: const [FontFeature.tabularFigures()],
                  color: AsfColors.textPrimary,
                  shadows: AsfShadows.vfdGlow(AsfColors.crimsonPulse),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    final readouts = Row(
      children: [
        Expanded(
          child: AeroLcdDisplay(
            label: 'LEQ',
            value: db == null ? '--' : db.round().toString(),
            unit: 'dB',
            glowColor: db == null ? AsfColors.phosphorEmerald : levelColor(db),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: AeroLcdDisplay(
            label: 'POINTS',
            value: '${scan.pointCount}',
            glowColor: AsfColors.amberPeak,
          ),
        ),
      ],
    );
    final stop = _Key(
      icon: Icons.stop,
      label: ScanScreen.stopLabel,
      onPressed: onStop,
      active: true,
    );

    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth >= _sideBySideWidth) {
          return Row(
            children: [
              ring,
              const SizedBox(width: 20),
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [readouts, const SizedBox(height: 16), stop],
                ),
              ),
            ],
          );
        }
        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(child: ring),
            const SizedBox(height: 16),
            readouts,
            const SizedBox(height: 16),
            stop,
          ],
        );
      },
    );
  }

  /// VFD color for a sound level: emerald when quiet, amber in the middle
  /// bands, crimson when loud.
  static Color levelColor(double db) => switch (DbColorScale.bandFor(db)) {
    DbBand.green => AsfColors.phosphorEmerald,
    DbBand.yellow || DbBand.orange => AsfColors.amberPeak,
    DbBand.red => AsfColors.crimsonPulse,
  };
}

/// Countdown ring as a liquid-chrome bezel around a recessed obsidian well,
/// with a glowing crimson arc showing the share of scan time still left.
class CountdownRingPainter extends CustomPainter {
  const CountdownRingPainter({required this.fraction});

  /// Remaining share of the scan, 0 to 1.
  final double fraction;

  static const double _bezel = 8;
  static const double _stroke = 8;
  static const double _gap = 4;

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final outer = size.shortestSide / 2;
    final outerRect = Rect.fromCircle(center: center, radius: outer);

    // Liquid-chrome bezel with a specular rim.
    canvas.drawCircle(
      center,
      outer,
      Paint()..shader = AsfGradients.liquidChrome.createShader(outerRect),
    );
    canvas.drawCircle(
      center,
      outer - 0.5,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..color = AsfColors.specularRim,
    );

    // Recessed well with a dark top inner edge.
    final well = outer - _bezel;
    final wellRect = Rect.fromCircle(center: center, radius: well);
    canvas.drawCircle(
      center,
      well,
      Paint()..shader = AsfGradients.vfdWell.createShader(wellRect),
    );
    canvas.drawCircle(
      center,
      well - 1,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            AsfColors.black.withValues(alpha: 0.9),
            AsfColors.black.withValues(alpha: 0),
          ],
        ).createShader(wellRect),
    );

    // Track and progress arc.
    final arcRadius = well - _gap - _stroke / 2;
    final arcRect = Rect.fromCircle(center: center, radius: arcRadius);
    canvas.drawCircle(
      center,
      arcRadius,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = _stroke
        ..color = AsfColors.chromeDark,
    );
    final sweep = 2 * math.pi * fraction.clamp(0.0, 1.0);
    if (sweep <= 0) return;
    canvas.drawArc(
      arcRect,
      -math.pi / 2,
      sweep,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeWidth = _stroke
        ..color = AsfColors.crimsonPulse.withValues(alpha: 0.55)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6),
    );
    canvas.drawArc(
      arcRect,
      -math.pi / 2,
      sweep,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeWidth = _stroke
        ..color = AsfColors.crimsonPulse,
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
        const Icon(
          Icons.check_circle_outline,
          size: 40,
          color: AsfColors.phosphorEmerald,
          shadows: AsfShadows.text,
        ),
        const SizedBox(height: 8),
        const _PanelText('Scan saved', emphasis: true),
        if (lowBattery) ...[
          const SizedBox(height: 8),
          const _PanelText('The scan ended early because the battery is low.'),
        ],
        const SizedBox(height: 16),
        GelButton(onPressed: onOpenMap, child: const _GelLabel('Show on map')),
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
        const Icon(
          Icons.error_outline,
          size: 40,
          color: AsfColors.crimsonPulse,
          shadows: AsfShadows.text,
        ),
        const SizedBox(height: 8),
        _PanelText(failureMessage(failure)),
        const SizedBox(height: 16),
        GelButton(onPressed: onRetry, child: const _GelLabel('Retry')),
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
