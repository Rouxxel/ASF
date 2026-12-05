import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mobile/core/db/app_database.dart' as db;
import 'package:mobile/core/theme/asf_theme.dart';
import 'package:mobile/features/sensing/presentation/live_meter.dart';
import 'package:mobile/features/sensing/domain/rolling_db_window.dart';
import 'package:mobile/features/walk/presentation/walk_controller.dart';
import 'package:mobile/features/walk/presentation/walk_screen.dart';

class FakeWalkController extends WalkController {
  FakeWalkController(this.initial);

  final WalkState initial;
  int starts = 0;
  int stops = 0;

  @override
  WalkState build() => initial;

  @override
  Future<void> start() async {
    starts++;
    state = WalkState(
      status: WalkStatus.running,
      sessionId: 1,
      startedAt: DateTime(2026, 1, 1, 12),
    );
  }

  @override
  Future<db.WalkSession?> stop() async {
    stops++;
    state = WalkState(saved: state.saved, rejected: state.rejected);
    return null;
  }
}

Future<FakeWalkController> pumpWalk(
  WidgetTester tester, {
  WalkState initial = const WalkState(),
  DateTime Function()? clock,
}) async {
  final fake = FakeWalkController(initial);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        walkControllerProvider.overrideWith(() => fake),
        liveDbStatsProvider.overrideWith(
          (ref) => const Stream<DbStats>.empty(),
        ),
        if (clock != null) walkClockProvider.overrideWithValue(clock),
      ],
      child: const MaterialApp(home: WalkScreen()),
    ),
  );
  await tester.pump();
  return fake;
}

void main() {
  testWidgets('tapping Start calls start and the button becomes Stop', (
    tester,
  ) async {
    final fake = await pumpWalk(tester, clock: () => DateTime(2026, 1, 1, 12));
    expect(find.text('Start'), findsOneWidget);
    expect(find.text('Stop'), findsNothing);

    await tester.tap(find.text('Start'));
    await tester.pump();

    expect(fake.starts, 1);
    expect(find.text('Stop'), findsOneWidget);
    expect(find.text('Start'), findsNothing);

    await tester.tap(find.text('Stop'));
    await tester.pump();
    expect(fake.stops, 1);
    expect(find.text('Start'), findsOneWidget);
  });

  testWidgets('shows saved and rejected counts from the controller', (
    tester,
  ) async {
    await pumpWalk(
      tester,
      initial: WalkState(
        status: WalkStatus.running,
        sessionId: 1,
        startedAt: DateTime(2026, 1, 1, 12),
        saved: 12,
        rejected: 3,
      ),
      clock: () => DateTime(2026, 1, 1, 12),
    );
    expect(find.text('12'), findsOneWidget);
    expect(find.text('3'), findsOneWidget);
    expect(find.text('SAVED'), findsOneWidget);
    expect(find.text('REJECTED'), findsOneWidget);
  });

  testWidgets('elapsed time ticks every second in monospace', (tester) async {
    final start = DateTime(2026, 1, 1, 12);
    var now = start;
    await pumpWalk(
      tester,
      initial: WalkState(
        status: WalkStatus.running,
        sessionId: 1,
        startedAt: start,
      ),
      clock: () => now,
    );
    expect(find.text('00:00:00'), findsOneWidget);

    now = start.add(const Duration(hours: 1, minutes: 2, seconds: 5));
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('01:02:05'), findsOneWidget);
    final text = tester.widget<Text>(find.text('01:02:05'));
    expect(text.style?.fontFamily, asfMonoFamily);
  });

  testWidgets('shows a message when the walk failed', (tester) async {
    await pumpWalk(
      tester,
      initial: const WalkState(
        status: WalkStatus.error,
        error: WalkError.permissionDenied,
      ),
    );
    expect(find.textContaining('permissions are required'), findsOneWidget);
    expect(find.text('Start'), findsOneWidget);
  });

  test('formatElapsed pads and clamps', () {
    expect(formatElapsed(Duration.zero), '00:00:00');
    expect(formatElapsed(const Duration(seconds: 3725)), '01:02:05');
    expect(formatElapsed(const Duration(seconds: -4)), '00:00:00');
  });
}
