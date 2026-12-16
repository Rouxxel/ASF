import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mobile/core/router/app_router.dart';
import 'package:mobile/features/sensing/data/audio_providers.dart';
import 'package:mobile/features/sensing/domain/rolling_db_window.dart';
import 'package:mobile/features/sensing/presentation/live_meter.dart';
import 'package:mobile/features/walk/data/walk_notification_channel.dart';
import 'package:mobile/features/walk/presentation/walk_controller.dart';
import 'package:mobile/features/walk/presentation/walk_notification_sync.dart';

/// Walk controller whose state the test sets directly; the transport
/// methods only record calls.
class _TestController extends WalkController {
  final List<String> calls = [];

  @override
  WalkState build() => const WalkState();

  void set(WalkState next) => state = next;

  @override
  void pause() => calls.add('pause');

  @override
  void resume() => calls.add('resume');

  @override
  Future<Never?> stop() async {
    calls.add('stop');
    return null;
  }
}

void main() {
  late FakeWalkNotificationChannel channel;
  late StreamController<DbStats> stats;
  late StreamController<double?> nowDb;
  late DateTime now;
  late ProviderContainer container;
  final start = DateTime(2025, 3, 4, 10);

  setUp(() {
    channel = FakeWalkNotificationChannel();
    stats = StreamController<DbStats>.broadcast();
    nowDb = StreamController<double?>.broadcast();
    now = start;
    container = ProviderContainer(
      overrides: [
        walkControllerProvider.overrideWith(_TestController.new),
        walkNotificationChannelProvider.overrideWithValue(channel),
        walkClockProvider.overrideWithValue(() => now),
        walkNotificationUpdateIntervalProvider.overrideWithValue(
          const Duration(seconds: 1),
        ),
        liveDbStatsProvider.overrideWith((ref) => stats.stream),
        liveNowDbProvider.overrideWith((ref) => nowDb.stream),
      ],
    );
    // Kept alive like AsfApp does.
    container.listen(walkNotificationSyncProvider, (_, _) {});
  });

  tearDown(() {
    container.dispose();
    unawaited(stats.close());
    unawaited(nowDb.close());
    unawaited(channel.close());
  });

  _TestController controller() =>
      container.read(walkControllerProvider.notifier) as _TestController;

  WalkState running({int saved = 0, int rejected = 0}) => WalkState(
    status: WalkStatus.running,
    sessionId: 1,
    startedAt: start,
    saved: saved,
    rejected: rejected,
  );

  /// Lets the stream and future callbacks run.
  Future<void> settle(WidgetTester tester) async {
    await tester.pump();
    await tester.pump();
  }

  /// Advances the clock and the fake timers by [d].
  Future<void> advance(WidgetTester tester, Duration d) async {
    now = now.add(d);
    await tester.pump(d);
  }

  testWidgets('START shows a running snapshot and STOP removes it', (
    tester,
  ) async {
    controller().set(running());
    await settle(tester);

    expect(channel.started, hasLength(1));
    expect(channel.started.single.status, WalkNotificationStatus.running);
    expect(channel.started.single.elapsed, Duration.zero);
    expect(container.read(walkNotificationSyncProvider), isTrue);

    controller().set(const WalkState(saved: 3));
    await settle(tester);

    expect(channel.stopCalls, 1);
    expect(container.read(walkNotificationSyncProvider), isFalse);

    // No more updates once stopped.
    final sent = channel.updates.length;
    await advance(tester, const Duration(seconds: 3));
    expect(channel.updates, hasLength(sent));
  });

  testWidgets('time ticks are pushed at most once per second', (tester) async {
    controller().set(running());
    await settle(tester);
    final initial = channel.updates.length;

    // Levels change many times within a second: nothing is sent until the
    // next tick.
    for (var i = 0; i < 5; i++) {
      stats.add(DbStats(leq: 50.0 + i, min: 40, max: 60));
      nowDb.add(55.0 + i);
      await advance(tester, const Duration(milliseconds: 150));
    }
    expect(channel.updates, hasLength(initial));

    await advance(tester, const Duration(milliseconds: 250));
    expect(channel.updates, hasLength(initial + 1));
    final tick = channel.updates.last;
    expect(tick.elapsed, const Duration(seconds: 1));
    expect(tick.leqDb, 54.0);
    expect(tick.nowDb, 59.0);

    await advance(tester, const Duration(seconds: 1));
    expect(channel.updates, hasLength(initial + 2));
    expect(
      channel.updates.last.elapsed,
      const Duration(seconds: 2),
    ); // Cancels the periodic update timer.
    container.dispose();
  });

  testWidgets('saved, rejected and status changes are pushed at once', (
    tester,
  ) async {
    controller().set(running());
    await settle(tester);
    final initial = channel.updates.length;

    now = now.add(const Duration(milliseconds: 300));
    controller().set(running(saved: 1));
    await tester.pump();
    expect(channel.updates, hasLength(initial + 1));
    expect(channel.updates.last.saved, 1);

    controller().set(running(saved: 1, rejected: 1));
    await tester.pump();
    expect(channel.updates, hasLength(initial + 2));
    expect(channel.updates.last.rejected, 1);

    controller().set(
      running(
        saved: 1,
        rejected: 1,
      ).copyWith(status: WalkStatus.pausedLowBattery),
    );
    await tester.pump();
    expect(channel.updates, hasLength(initial + 3));
    expect(
      channel.updates.last.status,
      WalkNotificationStatus.pausedLowBattery,
    ); // Cancels the periodic update timer.
    container.dispose();
  });

  testWidgets('pauses send their status and a frozen time', (tester) async {
    controller().set(running());
    await settle(tester);

    now = start.add(const Duration(seconds: 5));
    final pausedAt = now;
    controller().set(
      running().copyWith(status: WalkStatus.paused, pausedAt: pausedAt),
    );
    await tester.pump();
    expect(channel.updates.last.status, WalkNotificationStatus.paused);
    expect(channel.updates.last.elapsed, const Duration(seconds: 5));

    // The time stays frozen while paused: the ticks have nothing new.
    final sent = channel.updates.length;
    await advance(tester, const Duration(seconds: 3));
    expect(channel.updates, hasLength(sent));

    controller().set(
      running().copyWith(status: WalkStatus.pausedVehicle, pausedAt: pausedAt),
    );
    await tester.pump();
    expect(channel.updates.last.status, WalkNotificationStatus.pausedVehicle);
    expect(channel.updates.last.elapsed, const Duration(seconds: 5));

    // Resumed after 3 s of pause: the time continues from 5 s.
    controller().set(
      running().copyWith(pausedDuration: const Duration(seconds: 3)),
    );
    await tester.pump();
    expect(channel.updates.last.status, WalkNotificationStatus.running);
    expect(
      channel.updates.last.elapsed,
      const Duration(seconds: 5),
    ); // Cancels the periodic update timer.
    container.dispose();
  });

  testWidgets('a notification that cannot start gets no updates', (
    tester,
  ) async {
    channel.startResult = false;
    controller().set(running());
    await settle(tester);

    expect(channel.started, hasLength(1));
    expect(container.read(walkNotificationSyncProvider), isFalse);
    await advance(tester, const Duration(seconds: 3));
    controller().set(running(saved: 2));
    await tester.pump();
    expect(channel.updates, isEmpty);
  });

  testWidgets('the start made by the controller is reused', (tester) async {
    final shown = await container.read(walkNotificationStarterProvider).show();
    expect(shown, isTrue);

    controller().set(running());
    await settle(tester);

    expect(channel.started, hasLength(1));
    expect(
      container.read(walkNotificationSyncProvider),
      isTrue,
    ); // Cancels the periodic update timer.
    container.dispose();
  });

  testWidgets('a walk that fails after the start removes the notification', (
    tester,
  ) async {
    await container.read(walkNotificationStarterProvider).show();

    controller().set(
      const WalkState(status: WalkStatus.error, error: WalkError.storageFailed),
    );
    await settle(tester);

    expect(channel.stopCalls, 1);
  });

  testWidgets('notification keys drive the controller', (tester) async {
    controller().set(running());
    await settle(tester);

    channel.emit(WalkNotificationEvent.pause);
    await tester.pump();
    channel.emit(WalkNotificationEvent.resume);
    await tester.pump();
    channel.emit(WalkNotificationEvent.stop);
    await tester.pump();

    expect(controller().calls, [
      'pause',
      'resume',
      'stop',
    ]); // Cancels the periodic update timer.
    container.dispose();
  });

  testWidgets('a tap on the notification opens the Walk receiver once', (
    tester,
  ) async {
    final router = GoRouter(
      routes: [
        GoRoute(path: '/', builder: (_, _) => const Text('map')),
        GoRoute(path: AppRoutes.walk, builder: (_, _) => const Text('walk')),
      ],
    );
    addTearDown(router.dispose);
    container.dispose();
    container = ProviderContainer(
      overrides: [
        walkControllerProvider.overrideWith(_TestController.new),
        walkNotificationChannelProvider.overrideWithValue(channel),
        walkClockProvider.overrideWithValue(() => now),
        liveDbStatsProvider.overrideWith((ref) => stats.stream),
        liveNowDbProvider.overrideWith((ref) => nowDb.stream),
        appRouterProvider.overrideWithValue(router),
      ],
    );
    container.listen(walkNotificationSyncProvider, (_, _) {});
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp.router(routerConfig: router),
      ),
    );
    expect(find.text('map'), findsOneWidget);

    controller().set(running());
    await settle(tester);

    channel.emit(WalkNotificationEvent.open);
    await settle(tester);
    await tester.pumpAndSettle();
    expect(find.text('walk'), findsOneWidget);

    channel.emit(WalkNotificationEvent.open);
    await settle(tester);
    await tester.pumpAndSettle();
    expect(find.text('walk'), findsOneWidget);

    // Only one Walk receiver is on the stack: one pop returns to the map.
    router.pop();
    await tester.pumpAndSettle();
    expect(find.text('map'), findsOneWidget);
    expect(find.text('walk'), findsNothing);

    // Stop the periodic update timer before the test ends.
    controller().set(const WalkState());
    await settle(tester);
  });
}
