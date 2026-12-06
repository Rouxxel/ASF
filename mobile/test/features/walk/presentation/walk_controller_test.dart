import 'dart:async';

import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mobile/core/db/app_database.dart' as db;
import 'package:mobile/core/db/database_provider.dart';
import 'package:mobile/core/services/battery_service.dart';
import 'package:mobile/core/services/permission_service.dart';
import 'package:mobile/features/sensing/data/audio_level_service.dart';
import 'package:mobile/features/sensing/data/audio_providers.dart';
import 'package:mobile/features/sensing/data/location_providers.dart';
import 'package:mobile/features/sensing/data/location_service.dart';
import 'package:mobile/features/sensing/data/motion_service.dart';
import 'package:mobile/features/walk/data/reading_repository.dart';
import 'package:mobile/features/walk/data/walk_providers.dart';
import 'package:mobile/features/walk/data/walk_repository.dart';
import 'package:mobile/features/walk/presentation/walk_controller.dart';
import 'package:mobile/features/walk/presentation/walk_screen.dart';

class FakeAudioSource implements AudioLevelSource {
  final StreamController<DbSample> controller =
      StreamController<DbSample>.broadcast();

  @override
  Stream<DbSample> samples() => controller.stream;
}

/// Audio source whose subscription cancel never completes, like the
/// microphone plugin on some Android devices.
class HangingAudioSource implements AudioLevelSource {
  bool cancelRequested = false;

  @override
  Stream<DbSample> samples() => StreamController<DbSample>(
    onCancel: () {
      cancelRequested = true;
      return Completer<void>().future;
    },
  ).stream;
}

class CountingWalkRepository extends WalkRepository {
  CountingWalkRepository(super.database);

  int closes = 0;

  @override
  Future<db.WalkSession> closeSession(int id, DateTime endedAt) {
    closes++;
    return super.closeSession(id, endedAt);
  }
}

class FakeLocationSource implements LocationSource {
  final StreamController<LocationFix> controller =
      StreamController<LocationFix>.broadcast();

  @override
  Future<bool> isServiceEnabled() async => true;

  @override
  Future<LocationFix> currentPosition() => throw UnimplementedError();

  @override
  Stream<LocationFix> positions() => controller.stream;
}

class FakeBattery implements BatteryService {
  final StreamController<int> controller = StreamController<int>.broadcast();

  @override
  Future<int> getLevel() async => 100;

  @override
  Stream<int> get levelStream => controller.stream;
}

class FakePermissions implements PermissionService {
  FakePermissions({this.granted = true});

  final bool granted;

  @override
  Future<bool> isGranted(AppPermission permission) async => granted;

  @override
  Future<bool> request(AppPermission permission) async => granted;

  @override
  Future<bool> openSettings() async => true;
}

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;

  late db.AppDatabase database;
  late FakeAudioSource audio;
  late FakeLocationSource location;
  late FakeBattery battery;
  late ProviderContainer container;
  late DateTime now;
  late double northM;

  ProviderContainer makeContainer({
    bool permissionsGranted = true,
    AudioLevelSource? audioSource,
    WalkRepository? walkRepository,
  }) {
    return ProviderContainer(
      overrides: [
        databaseProvider.overrideWithValue(database),
        audioLevelSourceProvider.overrideWithValue(audioSource ?? audio),
        if (walkRepository != null)
          walkRepositoryProvider.overrideWithValue(walkRepository),
        locationSourceProvider.overrideWithValue(location),
        batteryServiceProvider.overrideWithValue(battery),
        permissionServiceProvider.overrideWithValue(
          FakePermissions(granted: permissionsGranted),
        ),
        walkClockProvider.overrideWithValue(() => now),
        motionServiceProvider.overrideWithValue(FakeMotionService()),
      ],
    );
  }

  setUp(() {
    database = db.AppDatabase.memory();
    audio = FakeAudioSource();
    location = FakeLocationSource();
    battery = FakeBattery();
    now = DateTime(2025, 3, 4, 10);
    northM = 0;
    container = makeContainer();
  });

  tearDown(() async {
    container.dispose();
    await database.close();
  });

  void emitAudio(double dbValue) =>
      audio.controller.add(DbSample(timestamp: DateTime.now(), db: dbValue));

  /// Emits a fix stamped [now]. [speed] is a Doppler speed with a valid
  /// accuracy.
  void emitFix(double accuracy, {double lat = 40.0, double? speed}) =>
      location.controller.add(
        LocationFix(
          latitude: lat,
          longitude: -3.0,
          accuracyMeters: accuracy,
          timestamp: now,
          speedMps: speed,
          speedAccuracyMps: speed == null ? null : 0.5,
        ),
      );

  /// Latitude [m] meters north of 40.0.
  double north(double m) => 40.0 + m / 111195.0;

  WalkState read() => container.read(walkControllerProvider);
  WalkController controller() =>
      container.read(walkControllerProvider.notifier);

  Future<void> elapse(WidgetTester tester, Duration d) async {
    await tester.pump(d);
    await tester.pump();
  }

  testWidgets('10 seconds of running saves 3 readings', (tester) async {
    await controller().start();
    await tester.pump();
    expect(read().status, WalkStatus.running);

    emitAudio(50);
    emitFix(5);
    await elapse(tester, const Duration(seconds: 10));

    expect(read().saved, 3);
    expect(read().rejected, 0);
    container.dispose();
  });

  testWidgets('a reading with 30 m accuracy is rejected and counted', (
    tester,
  ) async {
    await controller().start();
    await tester.pump();

    emitAudio(50);
    emitFix(30);
    await elapse(tester, const Duration(seconds: 7));

    expect(read().saved, 0);
    expect(read().rejected, 2);
    expect(read().consecutiveRejected, 2);

    emitFix(5);
    await elapse(tester, kLogInterval);
    expect(read().saved, 1);
    expect(read().consecutiveRejected, 0);
    container.dispose();
  });

  testWidgets('battery 14% pauses saving and 16% resumes', (tester) async {
    await controller().start();
    await tester.pump();
    emitAudio(50);
    emitFix(5);

    battery.controller.add(14);
    await tester.pump();
    expect(read().status, WalkStatus.pausedLowBattery);
    await elapse(tester, const Duration(seconds: 6));
    expect(read().saved, 0);

    battery.controller.add(16);
    await tester.pump();
    expect(read().status, WalkStatus.running);
    await elapse(tester, kLogInterval);
    expect(read().saved, 1);
    container.dispose();
  });

  testWidgets('stop closes the session with distance and average dB', (
    tester,
  ) async {
    await controller().start();
    await tester.pump();
    emitAudio(50);
    emitFix(5, lat: 40.0);
    await elapse(tester, kLogInterval);
    // 11 m in 3 s: an ordinary walking step for the speed gate.
    now = now.add(kLogInterval);
    emitFix(5, lat: 40.0001);
    await elapse(tester, kLogInterval);
    expect(read().saved, 2);
    final id = read().sessionId!;

    final closed = await tester.runAsync(() => controller().stop());

    expect(closed, isNotNull);
    expect(closed!.id, id);
    expect(closed.endedAt, now);
    expect(closed.distanceMeters, closeTo(11.1, 0.5));
    expect(closed.avgDb, closeTo(50, 0.01));
    expect(read().status, WalkStatus.idle);
    expect(read().sessionId, isNull);
    expect(read().saved, 2);
  });

  testWidgets('a saved reading carries the NOW level current at the tick', (
    tester,
  ) async {
    final nowLevels = <double?>[];
    final nowSub = container
        .read(audioLevelServiceProvider)
        .nowDb
        .listen(nowLevels.add);
    addTearDown(nowSub.cancel);

    await controller().start();
    await tester.pump();
    final id = read().sessionId!;

    emitAudio(50);
    emitFix(5);
    await elapse(tester, kLogInterval);
    final firstNow = nowLevels.last;

    emitAudio(80);
    await tester.pump();
    final secondNow = nowLevels.last;
    await elapse(tester, kLogInterval);
    expect(read().saved, 2);

    final rows = await tester.runAsync(
      () => ReadingRepository(database).forSession(id),
    );
    expect(firstNow, isNotNull);
    expect(firstNow!.isFinite, isTrue);
    expect(secondNow, isNot(firstNow));
    expect(rows!.map((r) => r.nowDb), [firstNow, secondNow]);
    container.dispose();
  });

  test('denied microphone permission ends in the error state', () async {
    container.dispose();
    container = makeContainer(permissionsGranted: false);
    await controller().start();
    expect(read().status, WalkStatus.error);
    expect(read().error, WalkError.permissionDenied);
    expect(read().sessionId, isNull);
  });

  group('pause and resume', () {
    late CountingWalkRepository walks;

    setUp(() {
      container.dispose();
      walks = CountingWalkRepository(database);
      container = makeContainer(walkRepository: walks);
    });

    testWidgets('no readings are saved while paused; resume saves again', (
      tester,
    ) async {
      await controller().start();
      await tester.pump();
      final id = read().sessionId!;
      emitAudio(50);
      emitFix(5);
      await elapse(tester, kLogInterval);
      expect(read().saved, 1);

      controller().pause();
      expect(read().status, WalkStatus.paused);
      expect(read().isPaused, isTrue);
      expect(read().isActive, isTrue);
      emitAudio(60);
      emitFix(5);
      await elapse(tester, const Duration(seconds: 9));
      expect(read().saved, 1);
      expect(read().rejected, 0);
      expect(read().sessionId, id);

      controller().resume();
      expect(read().status, WalkStatus.running);
      await elapse(tester, kLogInterval);
      expect(read().saved, 2);
      expect(read().sessionId, id);
      expect(walks.closes, 0);
      container.dispose();
    });

    testWidgets('elapsed time excludes the paused interval', (tester) async {
      final start = now;
      await controller().start();
      await tester.pump();
      expect(read().elapsedAt(now), Duration.zero);

      now = start.add(const Duration(seconds: 60));
      controller().pause();
      now = start.add(const Duration(seconds: 180));
      expect(read().elapsedAt(now), const Duration(seconds: 60));

      controller().resume();
      expect(read().pausedDuration, const Duration(seconds: 120));
      expect(read().pausedAt, isNull);
      now = start.add(const Duration(seconds: 210));
      expect(read().elapsedAt(now), const Duration(seconds: 90));

      controller().pause();
      now = start.add(const Duration(seconds: 240));
      controller().resume();
      now = start.add(const Duration(seconds: 250));
      expect(read().pausedDuration, const Duration(seconds: 150));
      expect(read().elapsedAt(now), const Duration(seconds: 100));
      container.dispose();
    });

    testWidgets('stop from paused closes the session once', (tester) async {
      final start = now;
      await controller().start();
      await tester.pump();
      final id = read().sessionId!;
      now = start.add(const Duration(seconds: 30));
      controller().pause();
      now = start.add(const Duration(seconds: 50));

      final results = await tester.runAsync(
        () =>
            Future.wait([controller().stop(), controller().stop()])
                .timeout(const Duration(seconds: 2)),
      );

      final closed = results!.whereType<db.WalkSession>().toList();
      expect(closed.map((s) => s.id), [id]);
      expect(closed.single.endedAt, now);
      expect(walks.closes, 1);
      expect(read().status, WalkStatus.idle);
      expect(read().isActive, isFalse);
      expect(read().sessionId, isNull);
      expect(read().pausedDuration, const Duration(seconds: 20));
    });

    testWidgets('a manual pause is not lifted by the battery', (tester) async {
      await controller().start();
      await tester.pump();

      controller().pause();
      battery.controller.add(14);
      await tester.pump();
      expect(read().status, WalkStatus.paused);
      battery.controller.add(16);
      await tester.pump();
      expect(read().status, WalkStatus.paused);

      battery.controller.add(14);
      await tester.pump();
      controller().resume();
      expect(read().status, WalkStatus.pausedLowBattery);

      battery.controller.add(16);
      await tester.pump();
      expect(read().status, WalkStatus.running);
      container.dispose();
    });

    testWidgets('pause works from the low battery pause', (tester) async {
      await controller().start();
      await tester.pump();
      battery.controller.add(14);
      await tester.pump();
      expect(read().status, WalkStatus.pausedLowBattery);

      controller().pause();
      expect(read().status, WalkStatus.paused);
      battery.controller.add(16);
      await tester.pump();
      controller().resume();
      expect(read().status, WalkStatus.running);
      container.dispose();
    });

    test('pause and resume do nothing without a walk', () {
      controller().pause();
      expect(read().status, WalkStatus.idle);
      controller().resume();
      expect(read().status, WalkStatus.idle);
      expect(read().pausedAt, isNull);
    });

    testWidgets('resume does nothing while running', (tester) async {
      await controller().start();
      await tester.pump();
      controller().resume();
      expect(read().status, WalkStatus.running);
      expect(read().pausedDuration, Duration.zero);
      container.dispose();
    });
  });

  group('vehicle speed', () {
    /// Emits one fix per second for [seconds] s, moving north at [speed]
    /// m/s. With [doppler] the fixes also report that Doppler speed.
    Future<void> walkFixes(
      WidgetTester tester, {
      required int seconds,
      double speed = 1.4,
      bool doppler = true,
    }) async {
      for (var i = 0; i < seconds; i++) {
        now = now.add(const Duration(seconds: 1));
        northM += speed;
        emitFix(5, lat: north(northM), speed: doppler ? speed : null);
        await tester.pump();
      }
    }

    Future<void> startWalk(WidgetTester tester) async {
      await controller().start();
      await tester.pump();
      emitAudio(50);
      emitFix(5, lat: north(northM), speed: 1.4);
      await tester.pump();
    }

    testWidgets('fixes at 1.4 m/s keep the walk running', (tester) async {
      await startWalk(tester);
      for (var i = 0; i < 3; i++) {
        await walkFixes(tester, seconds: 3);
        await elapse(tester, kLogInterval);
      }
      expect(read().status, WalkStatus.running);
      expect(read().saved, 3);
      expect(read().rejected, 0);
      container.dispose();
    });

    testWidgets('a 12 m/s Doppler fix pauses at once and saves nothing', (
      tester,
    ) async {
      await startWalk(tester);
      final id = read().sessionId!;
      await walkFixes(tester, seconds: 1);
      expect(read().status, WalkStatus.running);

      now = now.add(const Duration(seconds: 1));
      emitFix(5, lat: north(northM + 1.4), speed: 12);
      await tester.pump();
      expect(read().status, WalkStatus.pausedVehicle);
      expect(read().isPausedForVehicle, isTrue);
      expect(read().isActive, isTrue);
      expect(read().pausedAt, now);
      expect(read().sessionId, id);
      final frozen = read().elapsedAt(now);

      await elapse(tester, const Duration(seconds: 9));
      now = now.add(const Duration(seconds: 9));
      expect(read().saved, 0);
      expect(read().rejected, 0);
      expect(read().elapsedAt(now), frozen);
      container.dispose();
    });

    testWidgets('implied speed is used when there is no Doppler speed', (
      tester,
    ) async {
      await startWalk(tester);
      await walkFixes(tester, seconds: 2, doppler: false);
      expect(read().status, WalkStatus.running);
      await walkFixes(tester, seconds: 1, speed: 10, doppler: false);
      expect(read().status, WalkStatus.pausedVehicle);
      container.dispose();
    });

    testWidgets('20 s at walking speed resumes the same session', (
      tester,
    ) async {
      await startWalk(tester);
      final id = read().sessionId!;
      await walkFixes(tester, seconds: 2, speed: 12);
      expect(read().status, WalkStatus.pausedVehicle);
      final pausedAt = read().pausedAt!;

      // Still fast for a while, then walking: the first slow fix starts
      // the 20 s run.
      await walkFixes(tester, seconds: 5, speed: 12);
      await walkFixes(tester, seconds: 20);
      expect(read().status, WalkStatus.pausedVehicle);
      await walkFixes(tester, seconds: 1);
      expect(read().status, WalkStatus.running);
      expect(read().sessionId, id);
      expect(read().pausedAt, isNull);
      expect(read().pausedDuration, now.difference(pausedAt));

      await elapse(tester, kLogInterval);
      expect(read().saved, 1);
      container.dispose();
    });

    testWidgets('a fast or rejected fix restarts the 20 s run', (tester) async {
      await startWalk(tester);
      await walkFixes(tester, seconds: 1, speed: 12);
      expect(read().status, WalkStatus.pausedVehicle);

      await walkFixes(tester, seconds: 15);
      await walkFixes(tester, seconds: 1, speed: 9);
      await walkFixes(tester, seconds: 15);
      expect(read().status, WalkStatus.pausedVehicle);

      // A 300 m jump is rejected by the speed gate.
      now = now.add(const Duration(seconds: 1));
      emitFix(5, lat: north(northM + 300), speed: 1.4);
      await tester.pump();
      await walkFixes(tester, seconds: 15);
      expect(read().status, WalkStatus.pausedVehicle);
      await walkFixes(tester, seconds: 6);
      expect(read().status, WalkStatus.running);
      container.dispose();
    });

    testWidgets('a lone position spike is rejected, not a vehicle', (
      tester,
    ) async {
      await startWalk(tester);
      await walkFixes(tester, seconds: 2, doppler: false);

      // 60 m away one second later, with a walking Doppler speed.
      now = now.add(const Duration(seconds: 1));
      emitFix(5, lat: north(northM + 60), speed: 1.4);
      await tester.pump();
      expect(read().status, WalkStatus.running);
      await elapse(tester, kLogInterval);
      expect(read().saved, 0);
      expect(read().rejected, 1, reason: 'gate rejections count');

      await walkFixes(tester, seconds: 3, doppler: false);
      expect(read().status, WalkStatus.running);
      await elapse(tester, kLogInterval);
      expect(read().saved, 1);
      container.dispose();
    });

    testWidgets('PAUSE switches a vehicle pause to a manual pause', (
      tester,
    ) async {
      await startWalk(tester);
      await walkFixes(tester, seconds: 1, speed: 12);
      final pausedAt = read().pausedAt;
      expect(read().status, WalkStatus.pausedVehicle);

      now = now.add(const Duration(seconds: 5));
      controller().pause();
      expect(read().status, WalkStatus.paused);
      expect(read().pausedAt, pausedAt);

      // Walking speed no longer resumes a manual pause.
      await walkFixes(tester, seconds: 25);
      expect(read().status, WalkStatus.paused);
      controller().resume();
      expect(read().status, WalkStatus.running);
      expect(read().pausedDuration, now.difference(pausedAt!));
      container.dispose();
    });

    testWidgets('STOP closes the session from a vehicle pause', (tester) async {
      await startWalk(tester);
      final id = read().sessionId!;
      await walkFixes(tester, seconds: 1, speed: 12);
      expect(read().status, WalkStatus.pausedVehicle);
      final pausedAt = read().pausedAt!;
      now = now.add(const Duration(seconds: 10));

      final closed = await tester.runAsync(
        () => controller().stop().timeout(const Duration(seconds: 2)),
      );
      expect(closed?.id, id);
      expect(read().status, WalkStatus.idle);
      expect(read().pausedDuration, now.difference(pausedAt));
    });

    testWidgets('low battery during a vehicle pause resumes paused', (
      tester,
    ) async {
      await startWalk(tester);
      await walkFixes(tester, seconds: 1, speed: 12);
      battery.controller.add(14);
      await tester.pump();
      expect(read().status, WalkStatus.pausedVehicle);

      await walkFixes(tester, seconds: 21);
      expect(read().status, WalkStatus.pausedLowBattery);
      container.dispose();
    });
  });

  group('stop with a microphone that is slow to release', () {
    late HangingAudioSource hanging;
    late CountingWalkRepository walks;

    setUp(() {
      container.dispose();
      hanging = HangingAudioSource();
      walks = CountingWalkRepository(database);
      container = makeContainer(audioSource: hanging, walkRepository: walks);
    });

    testWidgets('one stop closes the session and returns to idle', (
      tester,
    ) async {
      await tester.runAsync(() => controller().start());
      expect(read().status, WalkStatus.running);
      final id = read().sessionId!;

      final closed = await tester.runAsync(
        () => controller().stop().timeout(const Duration(seconds: 2)),
      );

      expect(closed?.id, id);
      expect(closed?.endedAt, now);
      expect(hanging.cancelRequested, isTrue);
      expect(read().status, WalkStatus.idle);
      expect(read().sessionId, isNull);
      expect(walks.closes, 1);
    });

    testWidgets('state leaves running as soon as stop is called', (
      tester,
    ) async {
      await tester.runAsync(() => controller().start());
      final pending = controller().stop();
      expect(read().isActive, isFalse);
      await tester.runAsync(() => pending.timeout(const Duration(seconds: 2)));
    });

    testWidgets('two quick stops close the session exactly once', (
      tester,
    ) async {
      await tester.runAsync(() => controller().start());
      final id = read().sessionId!;

      final results = await tester.runAsync(
        () =>
            Future.wait([controller().stop(), controller().stop()])
                .timeout(const Duration(seconds: 2)),
      );

      expect(results!.whereType<db.WalkSession>().map((s) => s.id), [id]);
      expect(walks.closes, 1);
      expect(read().status, WalkStatus.idle);
    });

    testWidgets('one tap on STOP shows START again', (tester) async {
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(home: WalkScreen()),
        ),
      );
      await tester.tap(find.text('START'));
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 100)),
      );
      await tester.pump();
      expect(find.text('STOP'), findsOneWidget);

      await tester.tap(find.text('STOP'));
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 100)),
      );
      await tester.pump();

      expect(find.text('START'), findsOneWidget);
      expect(read().status, WalkStatus.idle);
      expect(hanging.cancelRequested, isTrue);
      expect(walks.closes, 1);
    });
  });
}
