import 'dart:async';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mobile/core/services/app_paths.dart';
import 'package:mobile/features/sensing/data/audio_level_service.dart';
import 'package:mobile/features/sensing/data/audio_providers.dart';
import 'package:mobile/features/sensing/data/location_providers.dart';
import 'package:mobile/features/sensing/data/location_service.dart';
import 'package:mobile/features/sensing/domain/rolling_db_window.dart';
import 'package:mobile/features/spots/data/photo_service.dart';
import 'package:mobile/features/spots/data/spot_providers.dart';
import 'package:mobile/features/spots/data/spot_repository.dart';
import 'package:mobile/features/spots/domain/spot.dart';
import 'package:mobile/features/spots/domain/spot_tag.dart';
import 'package:mobile/features/spots/presentation/pin_controller.dart';
import 'package:mobile/features/spots/presentation/quick_pin_screen.dart';

class FakeAudio implements AudioLevelService {
  FakeAudio({
    this.running = false,
    this.startResult = AudioStartResult.started,
  });

  bool running;
  AudioStartResult startResult;
  int starts = 0;
  int stops = 0;
  final controller = StreamController<DbStats>.broadcast();

  @override
  Stream<DbStats> get stats => controller.stream;

  @override
  bool get isRunning => running;

  @override
  Future<AudioStartResult> start() async {
    starts++;
    if (startResult == AudioStartResult.started) running = true;
    return startResult;
  }

  @override
  Future<void> stop() async {
    stops++;
    running = false;
  }

  @override
  Future<void> dispose() async {}

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class FakeLocation implements LocationService {
  FakeLocation(this.result);

  LocationResult result;
  int calls = 0;

  @override
  Future<LocationResult> currentPosition() async {
    calls++;
    return result;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

LocationResult fix(double accuracy) => LocationResult.success(
  LocationFix(
    latitude: 48.85,
    longitude: 2.35,
    accuracyMeters: accuracy,
    timestamp: DateTime(2026),
  ),
);

class FakeRepo implements SpotRepository {
  final List<Spot> created = [];

  @override
  Future<Spot> create(Spot spot) async {
    final stored = Spot(
      id: created.length + 1,
      title: spot.title,
      tag: spot.tag,
      notes: spot.notes,
      latitude: spot.latitude,
      longitude: spot.longitude,
      headingDeg: spot.headingDeg,
      dbAvg: spot.dbAvg,
      photoPath: spot.photoPath,
      createdAt: spot.createdAt,
    );
    created.add(stored);
    return stored;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class FakePhotos implements PhotoService {
  FakePhotos({this.path, this.denied = false});

  String? path;
  bool denied;

  @override
  Future<String?> capture() async {
    if (denied) throw const CameraPermissionDeniedException();
    return path;
  }
}

void main() {
  late FakeAudio audio;
  late FakeLocation location;
  late FakeRepo repo;
  late FakePhotos photos;
  late Directory tmp;

  setUp(() {
    audio = FakeAudio();
    location = FakeLocation(fix(5));
    repo = FakeRepo();
    photos = FakePhotos();
    tmp = Directory.systemTemp.createTempSync('quick_pin_test');
  });

  tearDown(() {
    audio.controller.close();
    tmp.deleteSync(recursive: true);
  });

  List<Override> overrides() => [
    audioLevelServiceProvider.overrideWithValue(audio),
    locationServiceProvider.overrideWithValue(location),
    spotRepositoryProvider.overrideWith((ref) async => repo),
    photoServiceProvider.overrideWith((ref) async => photos),
    appPathsProvider.overrideWith((ref) async => AppPaths(tmp.path)),
  ];

  const stats = DbStats(leq: 47.5, min: 40, max: 55);

  Future<ProviderContainer> makeContainer() async {
    final container = ProviderContainer(overrides: overrides());
    addTearDown(container.dispose);
    container.listen(pinControllerProvider, (_, _) {});
    await Future<void>.delayed(Duration.zero);
    audio.controller.add(stats);
    await Future<void>.delayed(Duration.zero);
    return container;
  }

  group('PinController', () {
    test('saves a spot with the fake dB, coordinates, tag and notes', () async {
      final container = await makeContainer();
      final c = container.read(pinControllerProvider.notifier);

      c.selectTag(SpotTag.cafe);
      await c.save(notes: '  Loud espresso machine ');

      final state = container.read(pinControllerProvider);
      expect(state.error, isNull);
      expect(state.saved, isNotNull);
      final spot = repo.created.single;
      expect(spot.dbAvg, closeTo(47.5, 1e-9));
      expect(spot.latitude, 48.85);
      expect(spot.longitude, 2.35);
      expect(spot.tag, SpotTag.cafe);
      expect(spot.notes, 'Loud espresso machine');
      expect(spot.headingDeg, isNull);
      expect(spot.photoPath, isNull);
    });

    test('rejects a fix above 25 m and does not save', () async {
      location.result = fix(25.1);
      final container = await makeContainer();
      final c = container.read(pinControllerProvider.notifier);

      await c.save();

      final state = container.read(pinControllerProvider);
      expect(state.error, PinError.poorAccuracy);
      expect(state.accuracyMeters, 25.1);
      expect(state.saved, isNull);
      expect(state.isSaving, isFalse);
      expect(repo.created, isEmpty);
    });

    test('retry after poor accuracy saves once the fix is good', () async {
      location.result = fix(60);
      final container = await makeContainer();
      final c = container.read(pinControllerProvider.notifier);
      await c.save();

      location.result = fix(25);
      await c.save();

      expect(container.read(pinControllerProvider).error, isNull);
      expect(repo.created, hasLength(1));
    });

    test('maps location failures and does not save', () async {
      final container = await makeContainer();
      final c = container.read(pinControllerProvider.notifier);
      const expected = {
        LocationFailure.permissionDenied: PinError.locationPermissionDenied,
        LocationFailure.serviceDisabled: PinError.locationServiceDisabled,
        LocationFailure.unavailable: PinError.locationUnavailable,
      };
      for (final entry in expected.entries) {
        location.result = LocationResult.failure(entry.key);
        await c.save();
        expect(container.read(pinControllerProvider).error, entry.value);
      }
      expect(repo.created, isEmpty);
    });

    test('does not save before the first sound reading', () async {
      final container = ProviderContainer(overrides: overrides());
      addTearDown(container.dispose);
      container.listen(pinControllerProvider, (_, _) {});
      await container.read(pinControllerProvider.notifier).save();

      expect(container.read(pinControllerProvider).error, PinError.noReading);
      expect(location.calls, 0);
      expect(repo.created, isEmpty);
    });

    test('photo is optional and is stored when taken', () async {
      final container = await makeContainer();
      final c = container.read(pinControllerProvider.notifier);

      photos.path = 'photos/p.jpg';
      await c.capturePhoto();
      expect(container.read(pinControllerProvider).photoPath, 'photos/p.jpg');
      await c.save();

      expect(repo.created.single.photoPath, 'photos/p.jpg');
    });

    test(
      'cancelled capture keeps no photo; denied camera sets error',
      () async {
        final container = await makeContainer();
        final c = container.read(pinControllerProvider.notifier);

        await c.capturePhoto();
        expect(container.read(pinControllerProvider).photoPath, isNull);
        expect(container.read(pinControllerProvider).error, isNull);

        photos.denied = true;
        await c.capturePhoto();
        expect(
          container.read(pinControllerProvider).error,
          PinError.cameraDenied,
        );
      },
    );

    test('starts audio when idle and stops it on dispose', () async {
      final container = await makeContainer();
      expect(audio.starts, 1);
      expect(audio.running, isTrue);

      container.dispose();

      expect(audio.stops, 1);
      expect(audio.running, isFalse);
    });

    test('leaves already running audio alone', () async {
      audio.running = true;
      final container = await makeContainer();
      expect(audio.starts, 0);

      container.dispose();

      expect(audio.stops, 0);
      expect(audio.running, isTrue);
    });

    test('reports a denied microphone', () async {
      audio.startResult = AudioStartResult.permissionDenied;
      final container = await makeContainer();

      expect(
        container.read(pinControllerProvider).error,
        PinError.microphoneDenied,
      );
      container.dispose();
      expect(audio.stops, 0);
    });
  });

  group('QuickPinScreen', () {
    Future<void> pump(WidgetTester tester) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: overrides(),
          child: const MaterialApp(home: QuickPinScreen()),
        ),
      );
      await tester.pump();
      audio.controller.add(stats);
      await tester.pump();
      await tester.pump();
    }

    testWidgets('shows the live level and saves with a chosen tag', (
      tester,
    ) async {
      await pump(tester);
      expect(find.text('48'), findsOneWidget);

      await tester.tap(find.text('Study'));
      await tester.pump();
      await tester.enterText(find.widgetWithText(TextField, 'Notes'), 'Hush');
      await tester.tap(find.text('Save spot'));
      await tester.pump();
      await tester.pump();

      final spot = repo.created.single;
      expect(spot.tag, SpotTag.study);
      expect(spot.notes, 'Hush');
      expect(spot.dbAvg, closeTo(47.5, 1e-9));
    });

    testWidgets('shows a retry message for poor accuracy and saves nothing', (
      tester,
    ) async {
      location.result = fix(40);
      await pump(tester);

      await tester.tap(find.text('Save spot'));
      await tester.pump();
      await tester.pump();

      expect(find.byKey(const Key('pin-error')), findsOneWidget);
      expect(find.textContaining('retry'), findsOneWidget);
      expect(repo.created, isEmpty);
    });

    testWidgets('custom tag text is used as the tag', (tester) async {
      await pump(tester);

      await tester.enterText(
        find.widgetWithText(TextField, 'Custom tag'),
        'Breezy Bench',
      );
      await tester.tap(find.text('Save spot'));
      await tester.pump();
      await tester.pump();

      expect(repo.created.single.tag, const SpotTag('Breezy Bench'));
      expect(repo.created.single.photoPath, isNull);
    });
  });
}
