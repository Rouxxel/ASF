import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mobile/core/theme/motion.dart';

const _period = Duration(milliseconds: 1000);

/// Records every value the repeating animation hands to its builder.
class _Probe {
  final values = <double>[];
  double get last => values.last;
}

Widget _animation(_Probe probe, {bool enabled = true, double rest = 0}) {
  return AeroRepeatingAnimation(
    duration: _period,
    restValue: rest,
    enabled: enabled,
    builder: (context, value, _) {
      probe.values.add(value);
      return const SizedBox.square(dimension: 10);
    },
  );
}

Widget _wrap(Widget child, {bool disableAnimations = false}) {
  return MediaQuery(
    data: MediaQueryData(disableAnimations: disableAnimations),
    child: Directionality(textDirection: TextDirection.ltr, child: child),
  );
}

AnimationController _controller(WidgetTester tester) {
  final state = tester.state(find.byType(AeroRepeatingAnimation));
  return (state as AeroRepeatingAnimationMixin).motionController;
}

/// Asserts the animation advances over time.
Future<void> _expectRunning(WidgetTester tester, _Probe probe) async {
  expect(_controller(tester).isAnimating, isTrue);
  await tester.pump(const Duration(milliseconds: 100));
  final a = probe.last;
  await tester.pump(const Duration(milliseconds: 250));
  expect(probe.last, isNot(a));
}

/// Asserts the animation holds [rest] and schedules no frames.
Future<void> _expectStopped(
  WidgetTester tester,
  _Probe probe, {
  double rest = 0,
}) async {
  await tester.pump();
  expect(_controller(tester).isAnimating, isFalse);
  expect(_controller(tester).value, rest);
  expect(tester.binding.hasScheduledFrame, isFalse);
  await tester.pumpAndSettle();
  expect(probe.last, rest);
}

Future<void> _setLifecycle(WidgetTester tester, AppLifecycleState s) async {
  tester.binding.handleAppLifecycleStateChanged(s);
  await tester.pump();
}

/// Moves resumed -> paused and back through the valid intermediate states.
Future<void> _pause(WidgetTester tester) async {
  for (final s in [
    AppLifecycleState.inactive,
    AppLifecycleState.hidden,
    AppLifecycleState.paused,
  ]) {
    await _setLifecycle(tester, s);
  }
}

Future<void> _resume(WidgetTester tester) async {
  for (final s in [
    AppLifecycleState.hidden,
    AppLifecycleState.inactive,
    AppLifecycleState.resumed,
  ]) {
    await _setLifecycle(tester, s);
  }
}

void main() {
  setUp(() {
    final binding = TestWidgetsFlutterBinding.ensureInitialized();
    binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
  });

  testWidgets('runs while motion is allowed', (tester) async {
    final probe = _Probe();
    await tester.pumpWidget(_wrap(_animation(probe)));
    await _expectRunning(tester, probe);
  });

  testWidgets('stops when disabled by AeroMotion override', (tester) async {
    final probe = _Probe();
    await tester.pumpWidget(
      _wrap(AeroMotion(enabled: true, child: _animation(probe))),
    );
    await _expectRunning(tester, probe);

    await tester.pumpWidget(
      _wrap(AeroMotion(enabled: false, child: _animation(probe, rest: 0.5))),
    );
    await _expectStopped(tester, probe, rest: 0.5);
  });

  testWidgets('stops when disabled by the provider override', (tester) async {
    final probe = _Probe();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [aeroMotionEnabledProvider.overrideWithValue(false)],
        child: _wrap(_animation(probe)),
      ),
    );
    await _expectStopped(tester, probe);
  });

  testWidgets('follows provider changes at runtime', (tester) async {
    final probe = _Probe();
    final container = ProviderContainer(
      overrides: [aeroMotionEnabledProvider.overrideWithValue(true)],
    );
    addTearDown(container.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: _wrap(_animation(probe)),
      ),
    );
    await _expectRunning(tester, probe);

    container.updateOverrides([
      aeroMotionEnabledProvider.overrideWithValue(false),
    ]);
    await _expectStopped(tester, probe);
  });

  testWidgets('stops when MediaQuery.disableAnimations is true', (
    tester,
  ) async {
    final probe = _Probe();
    await tester.pumpWidget(_wrap(_animation(probe)));
    await _expectRunning(tester, probe);

    await tester.pumpWidget(_wrap(_animation(probe), disableAnimations: true));
    await _expectStopped(tester, probe);
  });

  testWidgets('stops on AppLifecycleState.paused and resumes after', (
    tester,
  ) async {
    final probe = _Probe();
    await tester.pumpWidget(_wrap(_animation(probe)));
    await _expectRunning(tester, probe);

    await _pause(tester);
    await _expectStopped(tester, probe);

    await _resume(tester);
    await _expectRunning(tester, probe);
  });

  testWidgets('pause also stops animations under a real provider', (
    tester,
  ) async {
    final probe = _Probe();
    await tester.pumpWidget(ProviderScope(child: _wrap(_animation(probe))));
    await _expectRunning(tester, probe);

    final container = ProviderScope.containerOf(
      tester.element(find.byType(AeroRepeatingAnimation)),
    );
    await _pause(tester);
    expect(container.read(aeroMotionEnabledProvider), isFalse);
    await _expectStopped(tester, probe);

    await _resume(tester);
    expect(container.read(aeroMotionEnabledProvider), isTrue);
    await _expectRunning(tester, probe);
  });

  testWidgets('enabled: false holds the rest value', (tester) async {
    final probe = _Probe();
    await tester.pumpWidget(_wrap(_animation(probe, enabled: false, rest: 1)));
    await _expectStopped(tester, probe, rest: 1);
  });

  testWidgets('stops while muted by TickerMode', (tester) async {
    final probe = _Probe();
    await tester.pumpWidget(
      _wrap(TickerMode(enabled: false, child: _animation(probe))),
    );
    await _expectStopped(tester, probe);
  });

  testWidgets('AeroMotion.of combines the signals', (tester) async {
    late bool allowed;
    Widget probe() => Builder(
      builder: (context) {
        allowed = AeroMotion.of(context);
        return const SizedBox();
      },
    );

    await tester.pumpWidget(_wrap(probe()));
    expect(allowed, isTrue);

    await tester.pumpWidget(_wrap(probe(), disableAnimations: true));
    expect(allowed, isFalse);

    await tester.pumpWidget(_wrap(AeroMotion(enabled: false, child: probe())));
    expect(allowed, isFalse);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [aeroMotionEnabledProvider.overrideWithValue(false)],
        child: _wrap(probe()),
      ),
    );
    expect(allowed, isFalse);
  });
}
