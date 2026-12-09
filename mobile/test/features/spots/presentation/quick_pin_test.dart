import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mobile/core/services/app_paths.dart';
import 'package:mobile/core/theme/asf_theme.dart';
import 'package:mobile/core/theme/motion.dart';
import 'package:mobile/core/theme/tokens.dart';
import 'package:mobile/core/theme/widgets/aero_background.dart';
import 'package:mobile/core/theme/widgets/aero_faceplate.dart';
import 'package:mobile/core/theme/widgets/aero_hardware_key.dart';
import 'package:mobile/core/theme/widgets/aero_toggle.dart';
import 'package:mobile/core/theme/widgets/aero_top_bar.dart';
import 'package:mobile/core/theme/widgets/gel_button.dart';
import 'package:mobile/core/theme/widgets/glass_panel.dart';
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

  /// When set, [create] waits for it so tests can see the saving state.
  Completer<void>? gate;

  @override
  Future<Spot> create(Spot spot) async {
    await gate?.future;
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

  /// When set, [capture] waits for it so tests can see the capturing state.
  Completer<void>? gate;

  @override
  Future<String?> capture() async {
    await gate?.future;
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
  late StreamController<double?> nowDb;

  setUp(() {
    nowDb = StreamController<double?>.broadcast();
    audio = FakeAudio();
    location = FakeLocation(fix(5));
    repo = FakeRepo();
    photos = FakePhotos();
    tmp = Directory.systemTemp.createTempSync('quick_pin_test');
  });

  tearDown(() {
    audio.controller.close();
    nowDb.close();
    tmp.deleteSync(recursive: true);
  });

  List<Override> overrides() => [
    audioLevelServiceProvider.overrideWithValue(audio),
    liveNowDbProvider.overrideWith((ref) => nowDb.stream),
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
    Future<void> pump(WidgetTester tester, {double textScale = 1}) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            ...overrides(),
            aeroMotionEnabledProvider.overrideWithValue(false),
          ],
          child: MaterialApp(
            theme: asfTheme(),
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context)
                  .copyWith(textScaler: TextScaler.linear(textScale)),
              child: child!,
            ),
            home: const QuickPinScreen(),
          ),
        ),
      );
      await tester.pump();
      audio.controller.add(stats);
      await tester.pump();
      await tester.pump();
    }

    void setSurface(WidgetTester tester, Size size) {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
    }

    testWidgets('uses the hardware header and LCD readout, no AppBar', (
      tester,
    ) async {
      await pump(tester);

      expect(find.byType(AppBar), findsNothing);
      expect(find.byType(AeroTopBar), findsOneWidget);
      expect(find.text('QUICK PIN'), findsOneWidget);
      expect(find.text('MIC LIVE'), findsOneWidget);
      expect(find.byType(AeroBackground), findsOneWidget);
      expect(
        find.descendant(
          of: find.byKey(QuickPinScreen.levelKey),
          matching: find.text('48'),
        ),
        findsOneWidget,
      );
      expect(find.byType(AeroToggle), findsNWidgets(SpotTag.presets.length));
      expect(find.byType(ChoiceChip), findsNothing);
    });

    testWidgets('readout, tag and photo sit on faceplates; fields in wells', (
      tester,
    ) async {
      setSurface(tester, const Size(640, 1200));
      await pump(tester);

      expect(find.byType(AeroFaceplate), findsNWidgets(4));
      expect(find.byType(GlassPanel), findsNothing);
      Finder onPlate(Finder f) =>
          find.ancestor(of: f, matching: find.byType(AeroFaceplate));
      expect(onPlate(find.byKey(QuickPinScreen.nowKey)), findsOneWidget);
      expect(onPlate(find.byKey(QuickPinScreen.levelKey)), findsOneWidget);
      expect(onPlate(find.text('TAG')), findsOneWidget);
      expect(onPlate(find.text('PHOTO')), findsOneWidget);

      for (final label in ['Custom tag', 'Notes']) {
        final field = find.widgetWithText(TextField, label);
        expect(onPlate(field), findsOneWidget);
        final well = find.ancestor(
          of: field,
          matching: find.byWidgetPredicate(
            (w) =>
                w is DecoratedBox &&
                w.decoration is BoxDecoration &&
                (w.decoration as BoxDecoration).gradient ==
                    AsfGradients.vfdWell,
          ),
        );
        expect(well, findsOneWidget, reason: label);
        final text = tester.widget<TextField>(field);
        expect(text.style?.color, AsfColors.textPrimary);
        expect(text.decoration?.labelStyle?.color, AsfColors.textMuted);
      }
    });

    for (final size in const [Size(320, 640), Size(640, 320)]) {
      testWidgets('no overflow at ${size.width.toInt()}x${size.height.toInt()} '
          'with 1.3x text', (tester) async {
        setSurface(tester, size);
        location.result = fix(40);
        await pump(tester, textScale: 1.3);
        nowDb.add(123.4);
        await tester.pump();
        await tester.pump();
        expect(find.byKey(QuickPinScreen.nowKey), findsOneWidget);
        expect(tester.takeException(), isNull);

        // Show the photo frame and the longest error strip too.
        final container = ProviderScope.containerOf(
          tester.element(find.byType(QuickPinScreen)),
        );
        final controller = container.read(pinControllerProvider.notifier);
        photos.path = 'photos/p.jpg';
        await controller.capturePhoto();
        await controller.save();
        await tester.pump();
        expect(container.read(pinControllerProvider).photoPath, isNotNull);
        expect(
          container.read(pinControllerProvider).error,
          PinError.poorAccuracy,
        );

        // Scroll every list step by step so all content gets laid out.
        var sawFrame = false;
        var sawError = false;
        var sawSave = false;
        final lists = find.byType(ListView);
        for (var i = 0; i < lists.evaluate().length; i++) {
          for (var step = 0; step < 12; step++) {
            sawFrame |= find
                .byKey(QuickPinScreen.photoFrameKey)
                .evaluate()
                .isNotEmpty;
            sawError |= find
                .byKey(const Key('pin-error'))
                .evaluate()
                .isNotEmpty;
            sawSave |= find.text('SAVE SPOT').evaluate().isNotEmpty;
            expect(tester.takeException(), isNull);
            await tester.drag(lists.at(i), const Offset(0, -150));
            await tester.pump();
          }
        }
        expect(sawFrame, isTrue);
        expect(sawError, isTrue);
        expect(sawSave, isTrue);
        expect(tester.takeException(), isNull);
      });
    }

    for (final size in const [Size(320, 640), Size(640, 320)]) {
      final label = '${size.width.toInt()}x${size.height.toInt()}';

      testWidgets('tag pills fill 2 equal columns, odd last full width at '
          '$label with 1.3x text', (tester) async {
        setSurface(tester, size);
        await pump(tester, textScale: 1.3);

        final grid = tester.getRect(find.byKey(QuickPinScreen.tagGridKey));
        Rect pill(SpotTag tag) =>
            tester.getRect(find.widgetWithText(AeroToggle, tag.label));
        final presets = SpotTag.presets;
        expect(presets, hasLength(5));
        for (var i = 0; i + 1 < presets.length; i += 2) {
          final left = pill(presets[i]);
          final right = pill(presets[i + 1]);
          expect(left.top, moreOrLessEquals(right.top));
          expect(left.width, moreOrLessEquals(right.width));
          expect(left.height, moreOrLessEquals(right.height));
          expect(left.left, moreOrLessEquals(grid.left));
          expect(right.right, moreOrLessEquals(grid.right));
          expect(right.left, greaterThan(left.right));
        }
        final last = pill(presets.last);
        expect(last.left, moreOrLessEquals(grid.left));
        expect(last.right, moreOrLessEquals(grid.right));
        expect(last.top, greaterThan(pill(presets.first).bottom));

        // The grid spans the faceplate minus its symmetric padding.
        final plate = tester.getRect(
          find.ancestor(
            of: find.byKey(QuickPinScreen.tagGridKey),
            matching: find.byType(AeroFaceplate),
          ),
        );
        expect(
          grid.left - plate.left,
          moreOrLessEquals(plate.right - grid.right),
        );
        expect(plate.width - grid.width, lessThanOrEqualTo(40));

        // Labels scale down with the grid instead of wrapping or clipping.
        for (final tag in presets) {
          final text = find.descendant(
            of: find.widgetWithText(AeroToggle, tag.label),
            matching: find.byType(RichText),
          );
          final paragraph = tester.renderObject<RenderParagraph>(text);
          expect(paragraph.didExceedMaxLines, isFalse, reason: tag.label);
        }
        expect(tester.takeException(), isNull);
      });

      testWidgets('photo button spans the panel; with a photo it shares the '
          'row equally with REMOVE at $label with 1.3x text', (tester) async {
        setSurface(tester, size);
        await pump(tester, textScale: 1.3);
        final scrollable = find.byType(Scrollable).first;
        await tester.scrollUntilVisible(
          find.byKey(QuickPinScreen.photoGridKey),
          100,
          scrollable: scrollable,
        );

        Rect rectOf(Key key) => tester.getRect(find.byKey(key));
        var grid = rectOf(QuickPinScreen.photoGridKey);
        final plate = tester.getRect(
          find.ancestor(
            of: find.byKey(QuickPinScreen.photoGridKey),
            matching: find.byType(AeroFaceplate),
          ),
        );
        expect(
          grid.left - plate.left,
          moreOrLessEquals(plate.right - grid.right),
        );
        expect(plate.width - grid.width, lessThanOrEqualTo(40));

        AeroHardwareKey photoKey() => tester.widget<AeroHardwareKey>(
          find.byKey(QuickPinScreen.photoButtonKey),
        );
        var button = rectOf(QuickPinScreen.photoButtonKey);
        expect(photoKey().label, 'ADD PHOTO');
        expect(photoKey().icon, Icons.photo_camera);
        expect(find.text('ADD PHOTO'), findsOneWidget);
        expect(find.byKey(QuickPinScreen.removePhotoKey), findsNothing);
        expect(button.left, moreOrLessEquals(grid.left));
        expect(button.right, moreOrLessEquals(grid.right));

        photos.path = 'photos/p.jpg';
        await ProviderScope.containerOf(
          tester.element(find.byType(QuickPinScreen)),
        ).read(pinControllerProvider.notifier).capturePhoto();
        await tester.pump();
        await tester.pump();
        await tester.scrollUntilVisible(
          find.byKey(QuickPinScreen.photoGridKey),
          100,
          scrollable: scrollable,
        );

        expect(photoKey().label, 'RETAKE');
        expect(photoKey().icon, Icons.photo_camera);
        expect(find.text('RETAKE'), findsOneWidget);
        grid = rectOf(QuickPinScreen.photoGridKey);
        button = rectOf(QuickPinScreen.photoButtonKey);
        final remove = rectOf(QuickPinScreen.removePhotoKey);
        expect(button.left, moreOrLessEquals(grid.left));
        expect(remove.right, moreOrLessEquals(grid.right));
        expect(button.width, moreOrLessEquals(remove.width));
        expect(button.top, moreOrLessEquals(remove.top));
        expect(button.height, moreOrLessEquals(remove.height));
        expect(remove.left, greaterThan(button.right));
        expect(
          rectOf(QuickPinScreen.photoFrameKey).bottom,
          lessThanOrEqualTo(grid.top),
        );
        // Both keys are the same kind of hardware key; labels never wrap.
        final keys = find.descendant(
          of: find.byKey(QuickPinScreen.photoGridKey),
          matching: find.byType(AeroHardwareKey),
        );
        expect(keys, findsNWidgets(2));
        for (final label in ['RETAKE', 'REMOVE']) {
          final paragraph = tester.renderObject<RenderParagraph>(
            find.descendant(
              of: find.text(label),
              matching: find.byType(RichText),
            ),
          );
          expect(paragraph.didExceedMaxLines, isFalse, reason: label);
        }
        expect(tester.takeException(), isNull);
      });
    }

    /// Writes a solid [width] x [height] PNG under the temp documents
    /// directory and returns its stored relative path.
    Future<String> writePng(
      WidgetTester tester,
      String name,
      int width,
      int height,
    ) async {
      final relative = 'photos/$name';
      await tester.runAsync(() async {
        final recorder = ui.PictureRecorder();
        Canvas(recorder).drawRect(
          Rect.fromLTWH(0, 0, width.toDouble(), height.toDouble()),
          Paint()..color = AsfColors.crimsonPulse,
        );
        final image = await recorder.endRecording().toImage(width, height);
        final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
        image.dispose();
        final file = File('${tmp.path}/$relative');
        await file.create(recursive: true);
        await file.writeAsBytes(bytes!.buffer.asUint8List());
      });
      return relative;
    }

    Finder decodedPhoto() => find.descendant(
      of: find.byKey(QuickPinScreen.photoFrameKey),
      matching: find.byType(RawImage),
    );

    /// Lets real file IO and image decoding run until the photo shows.
    Future<void> waitForPhoto(WidgetTester tester) async {
      for (var i = 0; i < 100; i++) {
        if (decodedPhoto().evaluate().isNotEmpty &&
            tester.widget<RawImage>(decodedPhoto()).image != null) {
          return;
        }
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)),
        );
        await tester.pump();
      }
      fail('The photo never decoded');
    }

    Future<void> takePhoto(WidgetTester tester, String path) async {
      photos.path = path;
      await ProviderScope.containerOf(
        tester.element(find.byType(QuickPinScreen)),
      ).read(pinControllerProvider.notifier).capturePhoto();
      await tester.pump();
      await tester.pump();
    }

    Finder placeholderIcon() => find.descendant(
      of: find.byKey(QuickPinScreen.photoFrameKey),
      matching: find.byIcon(Icons.photo_camera),
    );

    /// Checks the frame spans the photo grid and its content (inside the
    /// 3 px bezel) has [aspectRatio] (width / height).
    void expectFullWidthFrame(WidgetTester tester, double aspectRatio) {
      final frame = tester.getRect(find.byKey(QuickPinScreen.photoFrameKey));
      final grid = tester.getRect(find.byKey(QuickPinScreen.photoGridKey));
      expect(frame.left, moreOrLessEquals(grid.left));
      expect(frame.width, moreOrLessEquals(grid.width));
      expect(
        (frame.width - 6) / (frame.height - 6),
        moreOrLessEquals(aspectRatio, epsilon: 0.02),
      );
    }

    for (final size in const [Size(320, 640), Size(640, 320)]) {
      final label = '${size.width.toInt()}x${size.height.toInt()}';
      for (final (name, w, h) in const [
        ('landscape.png', 400, 300),
        ('portrait.png', 300, 400),
      ]) {
        testWidgets('a $w x $h photo spans the grid width at its own aspect '
            'ratio at $label with 1.3x text', (tester) async {
          setSurface(tester, size);
          await pump(tester, textScale: 1.3);
          final path = await writePng(tester, name, w, h);
          await takePhoto(tester, path);
          await tester.scrollUntilVisible(
            find.byKey(QuickPinScreen.photoGridKey),
            100,
            scrollable: find.byType(Scrollable).first,
          );

          // Placeholder at 4:3 until the image has decoded.
          expect(placeholderIcon(), findsOneWidget);
          expectFullWidthFrame(tester, 4 / 3);

          await waitForPhoto(tester);
          await tester.scrollUntilVisible(
            find.byKey(QuickPinScreen.photoGridKey),
            100,
            scrollable: find.byType(Scrollable).first,
          );
          expect(placeholderIcon(), findsNothing);
          expectFullWidthFrame(tester, w / h);

          // Decoded at the displayed width instead of a small fixed size.
          final frame = tester.getRect(
            find.byKey(QuickPinScreen.photoFrameKey),
          );
          final image = tester.widget<RawImage>(decodedPhoto()).image!;
          expect(image.width, (frame.width - 6).round().clamp(0, w));
          expect(
            find.ancestor(
              of: find.byKey(QuickPinScreen.photoFrameKey),
              matching: find.byWidgetPredicate(
                (w) =>
                    w is Semantics &&
                    w.properties.image == true &&
                    w.properties.label == 'Photo attached',
              ),
            ),
            findsOneWidget,
          );

          // The whole screen still scrolls without overflow.
          final lists = find.byType(ListView);
          for (var i = 0; i < lists.evaluate().length; i++) {
            for (var step = 0; step < 12; step++) {
              expect(tester.takeException(), isNull);
              await tester.drag(lists.at(i), const Offset(0, -150));
              await tester.pump();
            }
          }
          expect(tester.takeException(), isNull);
        });
      }

      testWidgets('a missing photo file shows the 4:3 placeholder at full '
          'width at $label with 1.3x text', (tester) async {
        setSurface(tester, size);
        await pump(tester, textScale: 1.3);
        await takePhoto(tester, 'photos/missing.jpg');
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 100)),
        );
        await tester.pump();
        await tester.scrollUntilVisible(
          find.byKey(QuickPinScreen.photoGridKey),
          100,
          scrollable: find.byType(Scrollable).first,
        );

        expect(placeholderIcon(), findsOneWidget);
        expectFullWidthFrame(tester, 4 / 3);
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('photo key is inert while capturing and saving', (
      tester,
    ) async {
      AeroHardwareKey photoKey() => tester.widget<AeroHardwareKey>(
        find.byKey(QuickPinScreen.photoButtonKey),
      );
      photos.gate = Completer<void>();
      photos.path = 'photos/p.jpg';
      await pump(tester);
      expect(photoKey().onPressed, isNotNull);

      await tester.tap(find.byKey(QuickPinScreen.photoButtonKey));
      await tester.pump();
      expect(photoKey().onPressed, isNull);
      photos.gate!.complete();
      await tester.pump();
      await tester.pump();
      expect(photoKey().label, 'RETAKE');
      expect(photoKey().onPressed, isNotNull);

      repo.gate = Completer<void>();
      unawaited(
        ProviderScope.containerOf(tester.element(find.byType(QuickPinScreen)))
            .read(pinControllerProvider.notifier)
            .save(),
      );
      await tester.pump();
      await tester.pump();
      expect(photoKey().onPressed, isNull);
      repo.gate!.complete();
      await tester.pump();
      await tester.pump();
      expect(repo.created.single.photoPath, 'photos/p.jpg');
    });

    testWidgets('photo shows in a chrome frame and can be removed', (
      tester,
    ) async {
      await pump(tester);
      expect(find.byKey(QuickPinScreen.photoFrameKey), findsNothing);

      photos.path = 'photos/p.jpg';
      await tester.tap(find.text('ADD PHOTO'));
      await tester.pump();
      await tester.pump();

      expect(find.byKey(QuickPinScreen.photoFrameKey), findsOneWidget);
      expect(find.text('RETAKE'), findsOneWidget);

      await tester.tap(find.byTooltip('Remove photo'));
      await tester.pump();

      expect(find.byKey(QuickPinScreen.photoFrameKey), findsNothing);
      expect(find.text('ADD PHOTO'), findsOneWidget);
    });

    testWidgets('shows the live level and saves with a chosen tag', (
      tester,
    ) async {
      await pump(tester);
      expect(find.text('48'), findsOneWidget);

      await tester.tap(find.text('Study'));
      await tester.pump();
      await tester.enterText(find.widgetWithText(TextField, 'Notes'), 'Hush');
      await tester.tap(find.text('SAVE SPOT'));
      await tester.pump();
      await tester.pump();

      final spot = repo.created.single;
      expect(spot.tag, SpotTag.study);
      expect(spot.notes, 'Hush');
      expect(spot.dbAvg, closeTo(47.5, 1e-9));
    });

    Finder inLcd(Key key, String text) =>
        find.descendant(of: find.byKey(key), matching: find.text(text));

    testWidgets('NOW follows the instant stream; saved spot still uses LEQ', (
      tester,
    ) async {
      await pump(tester);
      expect(find.text('Saved value: LEQ (4 s average)'), findsOneWidget);
      expect(inLcd(QuickPinScreen.nowKey, '--'), findsOneWidget);
      expect(inLcd(QuickPinScreen.levelKey, '48'), findsOneWidget);

      nowDb.add(62.4);
      await tester.pump();
      await tester.pump();
      expect(inLcd(QuickPinScreen.nowKey, '62'), findsOneWidget);

      nowDb.add(81);
      await tester.pump();
      await tester.pump();
      expect(inLcd(QuickPinScreen.nowKey, '81'), findsOneWidget);
      expect(inLcd(QuickPinScreen.levelKey, '48'), findsOneWidget);

      nowDb.add(double.negativeInfinity);
      await tester.pump();
      await tester.pump();
      expect(inLcd(QuickPinScreen.nowKey, '--'), findsOneWidget);

      nowDb.add(30);
      await tester.pump();
      await tester.pump();
      expect(inLcd(QuickPinScreen.nowKey, '30'), findsOneWidget);
      nowDb.add(null);
      await tester.pump();
      await tester.pump();
      expect(inLcd(QuickPinScreen.nowKey, '--'), findsOneWidget);

      nowDb.add(90);
      await tester.pump();
      await tester.pump();
      await tester.tap(find.text('SAVE SPOT'));
      await tester.pump();
      await tester.pump();
      expect(repo.created.single.dbAvg, closeTo(47.5, 1e-9));
    });

    testWidgets('NOW sits beside LEQ when wide and above it when narrow', (
      tester,
    ) async {
      // 320x640: one column, 288 px wide -> side by side.
      setSurface(tester, const Size(320, 640));
      await pump(tester);
      var now = tester.getRect(find.byKey(QuickPinScreen.nowKey));
      var leq = tester.getRect(find.byKey(QuickPinScreen.levelKey));
      expect(now.top, leq.top);
      expect(now.right, lessThanOrEqualTo(leq.left));

      // 640x320: two columns, the left one is too narrow -> stacked.
      setSurface(tester, const Size(640, 320));
      await tester.pump();
      now = tester.getRect(find.byKey(QuickPinScreen.nowKey));
      leq = tester.getRect(find.byKey(QuickPinScreen.levelKey));
      expect(now.left, leq.left);
      expect(now.bottom, lessThanOrEqualTo(leq.top));
      expect(tester.takeException(), isNull);
    });

    testWidgets('shows a retry message for poor accuracy and saves nothing', (
      tester,
    ) async {
      location.result = fix(40);
      await pump(tester);

      await tester.tap(find.text('SAVE SPOT'));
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
      await tester.tap(find.text('SAVE SPOT'));
      await tester.pump();
      await tester.pump();

      expect(repo.created.single.tag, const SpotTag('Breezy Bench'));
      expect(repo.created.single.photoPath, isNull);
    });

    Finder saveKeyFinder() => find.byKey(QuickPinScreen.saveKey);

    AeroHardwareKey saveKey(WidgetTester tester) =>
        tester.widget<AeroHardwareKey>(saveKeyFinder());

    for (final size in const [Size(320, 640), Size(640, 320)]) {
      testWidgets('save is a full-width hardware key on its own faceplate at '
          '${size.width.toInt()}x${size.height.toInt()}', (tester) async {
        setSurface(tester, size);
        await pump(tester);
        await tester.scrollUntilVisible(
          saveKeyFinder(),
          100,
          scrollable: find.byType(Scrollable).first,
        );

        final key = saveKey(tester);
        expect(key.label, 'SAVE SPOT');
        expect(key.icon, Icons.push_pin);
        expect(key.ledColor, AsfColors.crimsonPulse);
        expect(key.onPressed, isNotNull);
        expect(find.byType(GelButton), findsNothing);

        final plate = find.ancestor(
          of: saveKeyFinder(),
          matching: find.byType(AeroFaceplate),
        );
        expect(plate, findsOneWidget);
        expect(
          find.descendant(of: plate, matching: find.byType(AeroHardwareKey)),
          findsOneWidget,
        );

        // The key fills the faceplate, and the faceplate fills its column
        // (the only one in portrait, the left one in landscape) minus the
        // list padding.
        final plateRect = tester.getRect(plate);
        final keyRect = tester.getRect(saveKeyFinder());
        expect(plateRect.width - keyRect.width, lessThanOrEqualTo(40));
        final list = find.ancestor(
          of: saveKeyFinder(),
          matching: find.byType(ListView),
        );
        final listRect = tester.getRect(list);
        final wide = size.width > size.height;
        expect(plateRect.left, listRect.left + 16);
        expect(plateRect.width, listRect.width - (wide ? 24 : 32));
        if (wide) expect(listRect.left, 0); // left column
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('save key is inert before the first reading', (tester) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            ...overrides(),
            aeroMotionEnabledProvider.overrideWithValue(false),
          ],
          child: MaterialApp(theme: asfTheme(), home: const QuickPinScreen()),
        ),
      );
      await tester.pump();
      await tester.pump();
      expect(saveKey(tester).onPressed, isNull);

      await tester.tap(saveKeyFinder(), warnIfMissed: false);
      await tester.pump();
      expect(location.calls, 0);
      expect(repo.created, isEmpty);

      audio.controller.add(stats);
      await tester.pump();
      await tester.pump();
      expect(saveKey(tester).onPressed, isNotNull);
    });

    testWidgets('save key is inert while saving, then the spot is saved', (
      tester,
    ) async {
      repo.gate = Completer<void>();
      await pump(tester);

      await tester.tap(saveKeyFinder());
      await tester.pump();
      await tester.pump();
      expect(saveKey(tester).label, 'SAVING');
      expect(saveKey(tester).onPressed, isNull);

      await tester.tap(saveKeyFinder(), warnIfMissed: false);
      repo.gate!.complete();
      await tester.pump();
      await tester.pump();
      expect(repo.created, hasLength(1));
      expect(find.text('Spot saved'), findsOneWidget);
    });
  });
}
