import 'dart:math' as math;
import 'dart:ui' show PointMode;

import 'package:flutter/foundation.dart';
import 'package:flutter/scheduler.dart';
import 'package:material_ui/material_ui.dart';

import '../motion.dart';
import '../tokens.dart';

/// Color band of one LED segment, chosen by its height in the column.
enum LedBand { emerald, amber, crimson }

/// Pure description of one visualizer frame: which segments are lit in each
/// column and where each peak-hold dot sits.
///
/// [AeroSpectrumVisualizer] paints exactly this model, so tests can check the
/// LED layout without reading pixels.
@immutable
class VisualizerFrame {
  const VisualizerFrame._({
    required this.segmentCount,
    required this.levels,
    required this.peaks,
    required this.litSegments,
    required this.peakSegments,
  });

  /// Builds a frame from normalized [levels] (0..1, one per column).
  ///
  /// Values are clamped to 0..1 (NaN counts as 0). [peaks] defaults to
  /// [levels]; a peak never sits below its column level.
  factory VisualizerFrame.compute({
    required List<double> levels,
    List<double>? peaks,
    int segmentCount = defaultSegmentCount,
  }) {
    assert(segmentCount >= 1, 'segmentCount must be at least 1');
    assert(
      peaks == null || peaks.length == levels.length,
      'peaks must have one value per level',
    );
    final clampedLevels = [for (final level in levels) clampLevel(level)];
    final clampedPeaks = [
      for (var i = 0; i < clampedLevels.length; i++)
        math.max(
          clampedLevels[i],
          peaks == null ? clampedLevels[i] : clampLevel(peaks[i]),
        ),
    ];
    return VisualizerFrame._(
      segmentCount: segmentCount,
      levels: List.unmodifiable(clampedLevels),
      peaks: List.unmodifiable(clampedPeaks),
      litSegments: List.unmodifiable([
        for (final level in clampedLevels) litCount(level, segmentCount),
      ]),
      peakSegments: List.unmodifiable([
        for (final peak in clampedPeaks) litCount(peak, segmentCount) - 1,
      ]),
    );
  }

  /// Segments per column when none is given (matches the design reference).
  static const int defaultSegmentCount = 14;

  /// Number of LED segments in every column.
  final int segmentCount;

  /// Clamped column levels (0..1).
  final List<double> levels;

  /// Clamped peak-hold levels (0..1), each at least the column level.
  final List<double> peaks;

  /// Lit segment count per column (0..[segmentCount]), counted from the
  /// bottom.
  final List<int> litSegments;

  /// Index (0 = bottom) of the highest segment the peak reaches per column,
  /// or -1 when the peak is at 0 and no dot is drawn. The dot is painted in
  /// the slot just above this segment, or on the top segment when it is the
  /// last one.
  final List<int> peakSegments;

  /// Number of columns.
  int get columnCount => levels.length;

  /// Lit segments for [level] out of [segmentCount] (rounded).
  static int litCount(double level, int segmentCount) =>
      (clampLevel(level) * segmentCount).round().clamp(0, segmentCount);

  /// Clamps [level] to 0..1; NaN becomes 0.
  static double clampLevel(double level) =>
      level.isNaN ? 0 : level.clamp(0.0, 1.0);

  /// Band of segment [segment] (0 = bottom): the lower half is emerald, up to
  /// 80% amber, and the rest crimson. The top segment is always crimson.
  static LedBand bandOf(int segment, int segmentCount) {
    final fraction = (segment + 1) / segmentCount;
    if (fraction <= 0.5) return LedBand.emerald;
    if (fraction <= 0.8) return LedBand.amber;
    return LedBand.crimson;
  }

  /// Token color of [band].
  static Color colorOf(LedBand band) => switch (band) {
    LedBand.emerald => AsfColors.phosphorEmerald,
    LedBand.amber => AsfColors.amberPeak,
    LedBand.crimson => AsfColors.crimsonPulse,
  };
}

/// Peak-hold physics: each peak jumps up to a higher level, holds there for
/// [hold], then falls with constant [gravity] until it meets the level.
///
/// Pure and clock-free: the caller passes the time step to [tick].
class VisualizerPeakTracker {
  VisualizerPeakTracker({
    this.hold = defaultHold,
    this.gravity = defaultGravity,
  });

  /// Default time a peak stays at its maximum before falling.
  static const Duration defaultHold = Duration(milliseconds: 600);

  /// Default fall acceleration in levels per second squared (a full-height
  /// peak reaches 0 in about 0.9 s).
  static const double defaultGravity = 2.5;

  /// Time a peak stays at its maximum before falling.
  final Duration hold;

  /// Fall acceleration in levels per second squared.
  final double gravity;

  List<double> _peaks = const [];
  List<Duration> _holdLeft = const [];
  List<double> _velocity = const [];

  /// Current peaks (0..1), one per column.
  List<double> get peaks => List.unmodifiable(_peaks);

  /// Sets every peak to its level and clears hold timers and fall speed.
  void reset(List<double> levels) {
    _peaks = [for (final level in levels) VisualizerFrame.clampLevel(level)];
    _holdLeft = List.filled(levels.length, Duration.zero);
    _velocity = List.filled(levels.length, 0);
  }

  /// Advances the physics by [elapsed] for the current [levels] and returns
  /// the new peaks. A change in column count resets the tracker.
  List<double> tick(List<double> levels, Duration elapsed) {
    if (levels.length != _peaks.length) {
      reset(levels);
      return peaks;
    }
    for (var i = 0; i < levels.length; i++) {
      final level = VisualizerFrame.clampLevel(levels[i]);
      if (level >= _peaks[i]) {
        _peaks[i] = level;
        _holdLeft[i] = hold;
        _velocity[i] = 0;
        continue;
      }
      var remaining = elapsed;
      if (_holdLeft[i] > Duration.zero) {
        final used = remaining < _holdLeft[i] ? remaining : _holdLeft[i];
        _holdLeft[i] -= used;
        remaining -= used;
      }
      if (remaining <= Duration.zero) continue;
      final seconds = remaining.inMicroseconds / Duration.microsecondsPerSecond;
      _velocity[i] += gravity * seconds;
      _peaks[i] -= _velocity[i] * seconds;
      if (_peaks[i] <= level) {
        _peaks[i] = level;
        _velocity[i] = 0;
      }
    }
    return peaks;
  }
}

/// Idle breathing pattern: a low, slow wave travelling across [columns]
/// columns. [t] is the 0..1 animation phase.
List<double> visualizerIdleLevels(int columns, double t) => [
  for (var i = 0; i < columns; i++)
    0.1 + 0.14 * (0.5 + 0.5 * math.sin(2 * math.pi * (t - i / columns))),
];

/// VFD LED spectrum visualizer (AESTHETIC.md 7.D.5): a recessed dot-matrix
/// screen with columns of rounded LED segments (emerald, amber, crimson by
/// height), floating peak-hold dots and an upper diagonal glare.
///
/// Pure painting: the caller supplies [levels] (normalized 0..1, any length,
/// typically 24, one column each). With [idle] the levels are ignored and the
/// columns show a slow breathing wave.
///
/// Peak-hold and falling physics run on a [Ticker] only while the motion
/// budget allows motion. With motion off the idle wave is frozen and peaks
/// are drawn at the current levels, so `pumpAndSettle` completes.
class AeroSpectrumVisualizer extends StatefulWidget {
  const AeroSpectrumVisualizer({
    super.key,
    required this.levels,
    this.idle = false,
    this.segmentCount = VisualizerFrame.defaultSegmentCount,
    this.peakHold = VisualizerPeakTracker.defaultHold,
    this.peakGravity = VisualizerPeakTracker.defaultGravity,
  }) : assert(segmentCount >= 1, 'segmentCount must be at least 1');

  /// Normalized column levels (0..1), one per column.
  final List<double> levels;

  /// Shows the idle breathing pattern instead of [levels].
  final bool idle;

  /// LED segments per column.
  final int segmentCount;

  /// Time a peak dot stays at its maximum before falling.
  final Duration peakHold;

  /// Peak fall acceleration in levels per second squared.
  final double peakGravity;

  /// Column count used for the idle pattern when [levels] is empty.
  static const int defaultColumnCount = 24;

  /// One cycle of the idle breathing wave.
  static const Duration idleCycle = AsfDurations.pulse;

  @override
  State<AeroSpectrumVisualizer> createState() => AeroSpectrumVisualizerState();
}

/// State of [AeroSpectrumVisualizer]; exposes the painted [frame] for tests.
class AeroSpectrumVisualizerState extends State<AeroSpectrumVisualizer>
    with
        TickerProviderStateMixin,
        AeroRepeatingAnimationMixin<AeroSpectrumVisualizer> {
  late final ValueNotifier<VisualizerFrame> _frame = ValueNotifier(
    _computeFrame(peaks: null),
  );
  late VisualizerPeakTracker _tracker = _newTracker();
  late final Ticker _physics = createTicker(_onTick);
  Duration _lastElapsed = Duration.zero;

  /// The frame currently painted.
  VisualizerFrame get frame => _frame.value;

  @override
  Duration get motionDuration => AeroSpectrumVisualizer.idleCycle;

  VisualizerPeakTracker _newTracker() =>
      VisualizerPeakTracker(hold: widget.peakHold, gravity: widget.peakGravity);

  List<double> get _displayLevels {
    if (!widget.idle) return widget.levels;
    final columns = widget.levels.isEmpty
        ? AeroSpectrumVisualizer.defaultColumnCount
        : widget.levels.length;
    return visualizerIdleLevels(columns, motionController.value);
  }

  VisualizerFrame _computeFrame({required List<double>? peaks}) {
    final levels = _displayLevels;
    return VisualizerFrame.compute(
      levels: levels,
      peaks: peaks != null && peaks.length == levels.length ? peaks : null,
      segmentCount: widget.segmentCount,
    );
  }

  void _onTick(Duration elapsed) {
    final step = elapsed - _lastElapsed;
    _lastElapsed = elapsed;
    final levels = _displayLevels;
    _frame.value = VisualizerFrame.compute(
      levels: levels,
      peaks: _tracker.tick(levels, step),
      segmentCount: widget.segmentCount,
    );
  }

  @override
  void syncMotion() {
    super.syncMotion();
    if (motionEnabled) {
      if (!_physics.isActive) {
        _tracker.reset(_displayLevels);
        _lastElapsed = Duration.zero;
        _physics.start();
      }
    } else {
      if (_physics.isActive) _physics.stop();
      _frame.value = _computeFrame(peaks: null);
    }
  }

  @override
  void didUpdateWidget(AeroSpectrumVisualizer oldWidget) {
    if (oldWidget.peakHold != widget.peakHold ||
        oldWidget.peakGravity != widget.peakGravity) {
      final peaks = _tracker.peaks;
      _tracker = _newTracker()..reset(peaks);
    }
    super.didUpdateWidget(oldWidget);
  }

  @override
  void dispose() {
    _physics.dispose();
    _frame.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return LimitedBox(
      maxWidth: 320,
      maxHeight: 160,
      child: SizedBox.expand(
        child: CustomPaint(painter: _VisualizerPainter(_frame)),
      ),
    );
  }
}

class _VisualizerPainter extends CustomPainter {
  _VisualizerPainter(this.frame) : super(repaint: frame);

  final ValueListenable<VisualizerFrame> frame;

  static const double _dotSpacing = 4;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final rect = Offset.zero & size;
    final well = RRect.fromRectAndRadius(
      rect,
      Radius.circular(math.min(10, size.shortestSide * 0.08)),
    );
    canvas
      ..save()
      ..clipRRect(well)
      ..drawRect(
        rect,
        Paint()..shader = AsfGradients.vfdWell.createShader(rect),
      );
    _paintDotMatrix(canvas, size);
    _paintColumns(canvas, rect, frame.value);
    canvas
      ..drawRect(
        rect,
        Paint()..shader = AsfGradients.vfdGlare.createShader(rect),
      )
      ..restore()
      ..drawRRect(
        well.deflate(0.5),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1
          ..color = AsfColors.chromeDark,
      );
  }

  void _paintDotMatrix(Canvas canvas, Size size) {
    final points = <Offset>[
      for (var y = _dotSpacing / 2; y < size.height; y += _dotSpacing)
        for (var x = _dotSpacing / 2; x < size.width; x += _dotSpacing)
          Offset(x, y),
    ];
    canvas.drawPoints(
      PointMode.points,
      points,
      Paint()
        ..color = AsfColors.dotMatrix
        ..strokeWidth = 1.2
        ..strokeCap = StrokeCap.round,
    );
  }

  void _paintColumns(Canvas canvas, Rect rect, VisualizerFrame frame) {
    final columns = frame.columnCount;
    if (columns == 0) return;
    final pad = math.min(10.0, rect.shortestSide * 0.06);
    final area = rect.deflate(pad);
    final count = frame.segmentCount;
    final columnWidth = area.width / columns;
    final slot = area.height / count;
    final segmentWidth = columnWidth * 0.74;
    final segmentHeight = slot * 0.64;
    final radius = Radius.circular(math.min(segmentWidth, segmentHeight) * 0.3);
    final glowBlur = MaskFilter.blur(
      BlurStyle.normal,
      math.max(1, segmentHeight * 0.6),
    );

    Rect segmentRect(int column, int segment) {
      final left = area.left + column * columnWidth;
      final top = area.bottom - (segment + 1) * slot;
      return Rect.fromLTWH(
        left + (columnWidth - segmentWidth) / 2,
        top + (slot - segmentHeight) / 2,
        segmentWidth,
        segmentHeight,
      );
    }

    final glow = Paint()..maskFilter = glowBlur;
    final fill = Paint();
    final gloss = Paint()
      ..color = AsfColors.specularWhite.withValues(alpha: 0.18);
    for (var column = 0; column < columns; column++) {
      final lit = frame.litSegments[column];
      for (var segment = 0; segment < count; segment++) {
        final color = VisualizerFrame.colorOf(
          VisualizerFrame.bandOf(segment, count),
        );
        final box = segmentRect(column, segment);
        final shape = RRect.fromRectAndRadius(box, radius);
        if (segment < lit) {
          glow.color = color.withValues(alpha: 0.45);
          canvas.drawRRect(shape, glow);
          fill.color = color;
          canvas
            ..drawRRect(shape, fill)
            ..drawRRect(
              RRect.fromRectAndRadius(
                Rect.fromLTWH(
                  box.left + 1,
                  box.top + 1,
                  box.width - 2,
                  box.height * 0.4,
                ),
                radius,
              ),
              gloss,
            );
        } else {
          fill.color = color.withValues(alpha: 0.07);
          canvas.drawRRect(shape, fill);
        }
      }
      final peakSegment = frame.peakSegments[column];
      if (peakSegment < 0) continue;
      final dotSlot = math.min(peakSegment + 1, count - 1);
      final box = segmentRect(column, dotSlot);
      final center = dotSlot == peakSegment ? box.topCenter : box.center;
      final dotRadius = math.max(
        1.0,
        math.min(segmentHeight * 0.32, segmentWidth * 0.18),
      );
      canvas
        ..drawCircle(
          center,
          dotRadius * 2,
          Paint()
            ..color = AsfColors.crimsonPulse.withValues(alpha: 0.4)
            ..maskFilter = MaskFilter.blur(BlurStyle.normal, dotRadius * 1.5),
        )
        ..drawCircle(
          center,
          dotRadius,
          Paint()..color = AsfColors.crimsonPulse,
        );
    }
  }

  @override
  bool shouldRepaint(_VisualizerPainter oldDelegate) =>
      oldDelegate.frame != frame;
}
