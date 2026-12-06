import 'dart:math' as math;
import 'dart:ui' show SemanticsAction;

import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mobile/core/theme/widgets/aero_rotary_knob.dart';

const double _size = 120;

/// Hosts a controlled knob over -10..10 in 0.5 steps, records every
/// [AeroRotaryKnob.onChanged] value and counts resets.
class _Harness {
  double value = 0;
  final changes = <double>[];
  var resets = 0;

  Widget build({
    bool enabled = true,
    AeroKnobFormatter? formatter,
    double textScale = 1,
  }) {
    return MaterialApp(
      home: MediaQuery(
        data: MediaQueryData(textScaler: TextScaler.linear(textScale)),
        child: Scaffold(
          body: Center(
            child: StatefulBuilder(
              builder: (context, setState) => AeroRotaryKnob(
                value: value,
                min: -10,
                max: 10,
                step: 0.5,
                label: 'CAL',
                formatter: formatter,
                onChanged: enabled
                    ? (v) {
                        changes.add(v);
                        setState(() => value = v);
                      }
                    : null,
                onReset: () {
                  resets++;
                  setState(() => value = 0);
                },
              ),
            ),
          ),
        ),
      ),
    );
  }
}

Offset _center(WidgetTester tester) =>
    tester.getCenter(find.byType(AeroRotaryKnob));

bool _onGrid(double v) {
  final steps = (v + 10) / 0.5;
  return (steps - steps.roundToDouble()).abs() < 1e-9;
}

/// Drags along the outer ring from [fromDeg] to [toDeg] (clockwise from
/// 12 o'clock) in small increments.
Future<void> _dragAround(
  WidgetTester tester,
  double fromDeg,
  double toDeg,
) async {
  final c = _center(tester);
  const ring = _size * 0.42;
  Offset at(double deg) {
    final a = deg * math.pi / 180;
    return c + Offset(math.sin(a), -math.cos(a)) * ring;
  }

  final gesture = await tester.startGesture(at(fromDeg));
  final steps = ((toDeg - fromDeg).abs() / 5).ceil();
  for (var i = 1; i <= steps; i++) {
    await gesture.moveTo(at(fromDeg + (toDeg - fromDeg) * i / steps));
    await tester.pump();
  }
  await gesture.up();
  // Let the double-tap recognizer's pointer-down timer expire.
  await tester.pump(kDoubleTapTimeout);
}

/// Drags from the knob center by [offset], then lets gesture timers expire.
Future<void> _dragFromCenter(WidgetTester tester, Offset offset) async {
  await tester.dragFrom(_center(tester), offset);
  await tester.pump(kDoubleTapTimeout);
}

void main() {
  group('vertical drag', () {
    testWidgets('up increases by the dragged share of the range', (
      tester,
    ) async {
      final h = _Harness();
      await tester.pumpWidget(h.build());
      // 50 px of the default 200 px extent is a quarter of the 20 dB range.
      await _dragFromCenter(tester, const Offset(0, -50));
      await tester.pump();
      expect(h.value, 5);
      expect(h.changes, isNotEmpty);
      expect(h.changes.every((v) => v > 0), isTrue);
      expect(find.text('5.0'), findsOneWidget);
    });

    testWidgets('down decreases', (tester) async {
      final h = _Harness();
      await tester.pumpWidget(h.build());
      await _dragFromCenter(tester, const Offset(0, 30));
      await tester.pump();
      expect(h.value, -3);
      expect(h.changes.every((v) => v < 0), isTrue);
    });

    testWidgets('values snap to step', (tester) async {
      final h = _Harness();
      await tester.pumpWidget(h.build());
      // 53 px is 5.3 dB raw, which snaps to 5.5.
      await _dragFromCenter(tester, const Offset(0, -53));
      await tester.pump();
      expect(h.value, 5.5);
      expect(h.changes.every(_onGrid), isTrue);
    });

    testWidgets('values clamp to min and max', (tester) async {
      final h = _Harness();
      await tester.pumpWidget(h.build());
      await _dragFromCenter(tester, const Offset(0, -400));
      await tester.pump();
      expect(h.value, 10);
      await _dragFromCenter(tester, const Offset(0, 600));
      await tester.pump();
      expect(h.value, -10);
      expect(h.changes.every((v) => v >= -10 && v <= 10), isTrue);
      expect(h.changes.every(_onGrid), isTrue);
    });

    testWidgets('fires one haptic tick per value change', (tester) async {
      final haptics = <Object?>[];
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async {
          if (call.method == 'HapticFeedback.vibrate') {
            haptics.add(call.arguments);
          }
          return null;
        },
      );
      addTearDown(
        () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          null,
        ),
      );
      final h = _Harness();
      await tester.pumpWidget(h.build());
      await _dragFromCenter(tester, const Offset(0, -40));
      await tester.pump();
      expect(h.changes, isNotEmpty);
      expect(haptics, hasLength(h.changes.length));
      expect(
        haptics.every((a) => a == 'HapticFeedbackType.selectionClick'),
        isTrue,
      );
    });
  });

  group('circular drag', () {
    testWidgets('clockwise on the ring increases', (tester) async {
      final h = _Harness();
      await tester.pumpWidget(h.build());
      // A quarter turn of the 270 degree sweep: 20 * 90 / 270 = 6.67 -> 6.5.
      await _dragAround(tester, -90, 0);
      expect(h.value, 6.5);
      expect(h.changes.every(_onGrid), isTrue);
    });

    testWidgets('counter-clockwise on the ring decreases', (tester) async {
      final h = _Harness();
      await tester.pumpWidget(h.build());
      await _dragAround(tester, 90, 0);
      expect(h.value, -6.5);
    });
  });

  testWidgets('double-tap calls the reset callback', (tester) async {
    final h = _Harness()..value = 4;
    await tester.pumpWidget(h.build());
    await tester.tapAt(_center(tester));
    await tester.pump(const Duration(milliseconds: 50));
    await tester.tapAt(_center(tester));
    await tester.pump(kDoubleTapTimeout);
    expect(h.resets, 1);
    expect(h.value, 0);
  });

  group('semantics', () {
    testWidgets('increase and decrease change the value by one step', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      final h = _Harness()..value = 2;
      await tester.pumpWidget(h.build());

      final node = find.semantics.byLabel('CAL');
      expect(
        tester.getSemantics(find.byType(AeroRotaryKnob)),
        matchesSemantics(
          label: 'CAL',
          value: '2.0',
          increasedValue: '2.5',
          decreasedValue: '1.5',
          isSlider: true,
          hasEnabledState: true,
          isEnabled: true,
          hasIncreaseAction: true,
          hasDecreaseAction: true,
        ),
      );

      tester.semantics.increase(node);
      await tester.pump();
      expect(h.value, 2.5);

      tester.semantics.decrease(node);
      await tester.pump();
      tester.semantics.decrease(node);
      await tester.pump();
      expect(h.value, 1.5);
      handle.dispose();
    });

    testWidgets('no increase action at max', (tester) async {
      final handle = tester.ensureSemantics();
      final h = _Harness()..value = 10;
      await tester.pumpWidget(h.build());
      final data = tester
          .getSemantics(find.byType(AeroRotaryKnob))
          .getSemanticsData();
      expect(data.hasAction(SemanticsAction.increase), isFalse);
      expect(data.hasAction(SemanticsAction.decrease), isTrue);
      handle.dispose();
    });
  });

  testWidgets('formatter drives the dial label', (tester) async {
    final h = _Harness()..value = 1.5;
    await tester.pumpWidget(
      h.build(formatter: (v) => '${v >= 0 ? '+' : ''}${v.toStringAsFixed(1)}'),
    );
    expect(find.text('+1.5'), findsOneWidget);
    expect(find.text('CAL'), findsOneWidget);
  });

  testWidgets('inert without onChanged', (tester) async {
    final h = _Harness()..value = 3;
    await tester.pumpWidget(h.build(enabled: false));
    await _dragFromCenter(tester, const Offset(0, -80));
    await tester.tapAt(_center(tester));
    await tester.pump(const Duration(milliseconds: 50));
    await tester.tapAt(_center(tester));
    await tester.pump(kDoubleTapTimeout);
    expect(h.changes, isEmpty);
    expect(h.resets, 0);
    expect(h.value, 3);
  });

  for (final size in const [Size(320, 640), Size(640, 320)]) {
    testWidgets('lays out without overflow at $size and 1.3x text', (
      tester,
    ) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final h = _Harness()..value = -9.5;
      await tester.pumpWidget(
        h.build(formatter: (v) => '${v.toStringAsFixed(1)} dB', textScale: 1.3),
      );
      expect(tester.takeException(), isNull);
      expect(find.text('-9.5 dB'), findsOneWidget);
    });
  }
}
