import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mobile/core/theme/motion.dart';
import 'package:mobile/core/theme/widgets/aero_spectrum_visualizer.dart';

const _segments = VisualizerFrame.defaultSegmentCount;

List<double> _uniform(double level, [int columns = 24]) =>
    List.filled(columns, level);

Widget _host(
  Widget child, {
  Size size = const Size(320, 160),
  bool motion = false,
}) {
  return AeroMotion(
    enabled: motion,
    child: Directionality(
      textDirection: TextDirection.ltr,
      child: Center(
        child: SizedBox.fromSize(size: size, child: child),
      ),
    ),
  );
}

AeroSpectrumVisualizerState _state(WidgetTester tester) => tester
    .state<AeroSpectrumVisualizerState>(find.byType(AeroSpectrumVisualizer));

void main() {
  group('VisualizerFrame', () {
    test('level 1.0 lights every segment with crimson on top', () {
      final frame = VisualizerFrame.compute(levels: _uniform(1));
      expect(frame.columnCount, 24);
      expect(frame.litSegments, everyElement(_segments));
      expect(VisualizerFrame.bandOf(_segments - 1, _segments), LedBand.crimson);
      expect(VisualizerFrame.bandOf(_segments - 2, _segments), LedBand.crimson);
      expect(VisualizerFrame.bandOf(0, _segments), LedBand.emerald);
    });

    test('level 0 lights none and draws no peak', () {
      final frame = VisualizerFrame.compute(levels: _uniform(0));
      expect(frame.litSegments, everyElement(0));
      expect(frame.peakSegments, everyElement(-1));
    });

    test('bands run emerald, amber, crimson from the bottom', () {
      final bands = [
        for (var s = 0; s < _segments; s++)
          VisualizerFrame.bandOf(s, _segments),
      ];
      expect(bands.indexOf(LedBand.amber), greaterThan(0));
      expect(
        bands.indexOf(LedBand.crimson),
        greaterThan(bands.lastIndexOf(LedBand.amber)),
      );
      expect(
        bands.lastIndexOf(LedBand.emerald),
        lessThan(bands.indexOf(LedBand.amber)),
      );
      expect(VisualizerFrame.colorOf(LedBand.amber), const Color(0xFFFFB800));
    });

    test('clamps out-of-range and NaN levels, peaks never below level', () {
      final frame = VisualizerFrame.compute(
        levels: [-1, 2, double.nan, 0.5],
        peaks: [0, 0, 0, 0.2],
      );
      expect(frame.levels, [0, 1, 0, 0.5]);
      expect(frame.litSegments, [0, _segments, 0, 7]);
      expect(frame.peaks, [0, 1, 0, 0.5]);
      expect(frame.peakSegments, [-1, _segments - 1, -1, 6]);
    });

    test('peak above the level reports its own segment', () {
      final frame = VisualizerFrame.compute(levels: [0.2], peaks: [0.75]);
      expect(frame.litSegments.single, 3);
      expect(frame.peakSegments.single, 10);
    });
  });

  group('VisualizerPeakTracker', () {
    test('peak holds at the max for the hold time, then falls', () {
      final tracker = VisualizerPeakTracker(
        hold: const Duration(milliseconds: 500),
        gravity: 2,
      )..reset([0]);
      tracker.tick([1], const Duration(milliseconds: 16));
      expect(tracker.peaks.single, 1);

      tracker.tick([0], const Duration(milliseconds: 300));
      expect(tracker.peaks.single, 1);
      tracker.tick([0], const Duration(milliseconds: 200));
      expect(tracker.peaks.single, 1);

      tracker.tick([0], const Duration(milliseconds: 100));
      final afterFirstFall = tracker.peaks.single;
      expect(afterFirstFall, lessThan(1));
      tracker.tick([0], const Duration(milliseconds: 100));
      final secondStep = afterFirstFall - tracker.peaks.single;
      expect(secondStep, greaterThan(1 - afterFirstFall));

      for (var i = 0; i < 20; i++) {
        tracker.tick([0], const Duration(milliseconds: 100));
      }
      expect(tracker.peaks.single, 0);
    });

    test('peak stops at the current level and rises with it', () {
      final tracker = VisualizerPeakTracker(hold: Duration.zero, gravity: 10)
        ..reset([0.9]);
      tracker.tick([0.4], const Duration(seconds: 1));
      expect(tracker.peaks.single, 0.4);
      tracker.tick([0.6], const Duration(milliseconds: 16));
      expect(tracker.peaks.single, 0.6);
    });

    test('a column count change resets the peaks', () {
      final tracker = VisualizerPeakTracker()..reset([1]);
      expect(tracker.tick([0.2, 0.3], const Duration(seconds: 1)), [0.2, 0.3]);
    });
  });

  group('AeroSpectrumVisualizer', () {
    for (final size in const [Size(320, 160), Size(640, 200)]) {
      testWidgets('renders at ${size.width}x${size.height}', (tester) async {
        await tester.pumpWidget(
          _host(AeroSpectrumVisualizer(levels: _uniform(0.6)), size: size),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(_state(tester).frame.litSegments, everyElement(8));

        await tester.pumpWidget(
          _host(
            AeroSpectrumVisualizer(levels: _uniform(1, 7), segmentCount: 5),
            size: size,
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(_state(tester).frame.litSegments, everyElement(5));
      });
    }

    testWidgets('idle mode settles when motion is disabled', (tester) async {
      await tester.pumpWidget(
        _host(const AeroSpectrumVisualizer(levels: [], idle: true)),
      );
      await tester.pumpAndSettle();
      expect(tester.binding.hasScheduledFrame, isFalse);
      final frame = _state(tester).frame;
      expect(frame.columnCount, AeroSpectrumVisualizer.defaultColumnCount);
      expect(frame.litSegments, everyElement(lessThan(_segments ~/ 2)));
      expect(frame.litSegments.toSet().length, greaterThan(1));
    });

    testWidgets('without motion peaks follow the current levels', (
      tester,
    ) async {
      await tester.pumpWidget(
        _host(AeroSpectrumVisualizer(levels: _uniform(1, 4))),
      );
      await tester.pumpWidget(
        _host(AeroSpectrumVisualizer(levels: _uniform(0.25, 4))),
      );
      await tester.pumpAndSettle();
      final frame = _state(tester).frame;
      expect(frame.peaks, everyElement(0.25));
      expect(frame.peakSegments, everyElement(3));
    });

    testWidgets('with motion the peak holds, then falls', (tester) async {
      Widget visualizer(double level) => _host(
        AeroSpectrumVisualizer(
          levels: _uniform(level, 4),
          peakHold: const Duration(milliseconds: 400),
        ),
        motion: true,
      );

      await tester.pumpWidget(visualizer(1));
      await tester.pump(const Duration(milliseconds: 16));
      await tester.pumpWidget(visualizer(0));
      await tester.pump(const Duration(milliseconds: 16));
      await tester.pump(const Duration(milliseconds: 300));
      expect(_state(tester).frame.peaks, everyElement(1));
      expect(_state(tester).frame.peakSegments, everyElement(_segments - 1));
      expect(_state(tester).frame.litSegments, everyElement(0));

      await tester.pump(const Duration(milliseconds: 300));
      final falling = _state(tester).frame.peaks.first;
      expect(falling, lessThan(1));
      expect(falling, greaterThan(0));

      await tester.pump(const Duration(seconds: 2));
      expect(_state(tester).frame.peakSegments, everyElement(-1));

      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('idle breathing moves while motion is enabled', (tester) async {
      await tester.pumpWidget(
        _host(
          AeroSpectrumVisualizer(levels: _uniform(0), idle: true),
          motion: true,
        ),
      );
      await tester.pump(const Duration(milliseconds: 16));
      final first = _state(tester).frame.levels;
      await tester.pump(AeroSpectrumVisualizer.idleCycle ~/ 4);
      expect(_state(tester).frame.levels, isNot(first));
      await tester.pumpWidget(const SizedBox());
    });
  });
}
