import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mobile/core/db/app_database.dart' as db;
import 'package:mobile/core/services/app_paths.dart';
import 'package:mobile/core/theme/asf_theme.dart';
import 'package:mobile/core/theme/motion.dart';
import 'package:mobile/core/theme/tokens.dart';
import 'package:mobile/core/theme/widgets/aero_faceplate.dart';
import 'package:mobile/core/theme/widgets/aero_hardware_key.dart';
import 'package:mobile/core/theme/widgets/aero_lcd_display.dart';
import 'package:mobile/core/theme/widgets/aero_top_bar.dart';
import 'package:mobile/core/theme/widgets/gel_button.dart';
import 'package:mobile/core/theme/widgets/glass_panel.dart';
import 'package:mobile/features/spots/data/spot_providers.dart';
import 'package:mobile/features/spots/data/spot_repository.dart';
import 'package:mobile/features/spots/domain/spot.dart';
import 'package:mobile/features/spots/domain/spot_tag.dart';
import 'package:mobile/features/spots/presentation/spot_detail_screen.dart';

void main() {
  late db.AppDatabase database;
  late Directory tmp;
  late SpotRepository repo;

  setUp(() async {
    database = db.AppDatabase.memory();
    tmp = await Directory.systemTemp.createTemp('spot_detail_test');
    repo = SpotRepository(database, AppPaths(tmp.path));
  });

  tearDown(() async {
    await database.close();
    await tmp.delete(recursive: true);
  });

  Spot spot({
    String? glb,
    String? photo,
    String title = 'Quiet corner',
    SpotTag? tag = SpotTag.study,
    String? notes = 'Near the window',
  }) => Spot(
    title: title,
    tag: tag,
    notes: notes,
    latitude: 1,
    longitude: 2,
    dbAvg: 41.2,
    glbPath: glb,
    photoPath: photo,
    createdAt: DateTime(2025, 3, 4, 5, 6),
  );

  Future<void> pump(
    WidgetTester tester,
    String id, {
    List<String>? visited,
    double textScale = 1,
  }) async {
    final router = GoRouter(
      initialLocation: '/start',
      routes: [
        GoRoute(
          path: '/start',
          builder: (_, _) => Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () => context.push('/spot/$id'),
                child: const Text('open'),
              ),
            ),
          ),
        ),
        GoRoute(
          path: '/spot/:id',
          builder: (_, state) =>
              SpotDetailScreen(id: state.pathParameters['id']!),
        ),
        GoRoute(
          path: '/viewer/:spotId',
          builder: (_, state) {
            visited?.add(state.pathParameters['spotId']!);
            return const Scaffold(body: Text('viewer page'));
          },
        ),
      ],
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          spotRepositoryProvider.overrideWith((ref) async => repo),
          appPathsProvider.overrideWith((ref) async => AppPaths(tmp.path)),
          aeroMotionEnabledProvider.overrideWithValue(false),
        ],
        child: MaterialApp.router(
          theme: asfTheme(),
          routerConfig: router,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: TextScaler.linear(textScale)),
            child: child!,
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
  }

  Future<void> settle(WidgetTester tester, {bool photo = false}) async {
    for (var i = 0; i < 5; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await tester.pump(const Duration(milliseconds: 200));
    }
    // A missing photo file fails through real file IO, which can take longer
    // under a loaded test run: wait until the frame shows its fallback.
    for (var i = 0; photo && i < 100; i++) {
      if (find.text('Photo unavailable').evaluate().isNotEmpty) break;
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await tester.pump();
    }
  }

  testWidgets('hides View 3D when there is no GLB', (tester) async {
    final saved = (await tester.runAsync(() => repo.create(spot())))!;
    await pump(tester, '${saved.id}');
    await settle(tester);
    expect(find.text('Near the window'), findsOneWidget);
    expect(find.text('41.2'), findsOneWidget);
    expect(find.bySemanticsLabel('AVG NOISE 41.2 dB'), findsOneWidget);
    expect(find.byType(AeroLcdDisplay), findsOneWidget);
    expect(find.text('STUDY'), findsOneWidget);
    expect(find.text('VIEW 3D'), findsNothing);
    expect(find.byKey(SpotDetailScreen.view3dKey), findsNothing);
  });

  testWidgets('shows View 3D and opens the viewer when a GLB exists', (
    tester,
  ) async {
    final saved = (await tester.runAsync(
      () => repo.create(spot(glb: 'models/a.glb')),
    ))!;
    final visited = <String>[];
    await pump(tester, '${saved.id}', visited: visited);
    await settle(tester);
    expect(find.text('VIEW 3D'), findsOneWidget);
    await tester.tap(find.byKey(SpotDetailScreen.view3dKey));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('viewer page'), findsOneWidget);
    expect(visited, ['${saved.id}']);
  });

  testWidgets('shows a not-found state for an invalid or missing id', (
    tester,
  ) async {
    await pump(tester, 'abc');
    expect(find.text('Spot not found'), findsOneWidget);
  });

  testWidgets('shows a not-found state for a missing spot', (tester) async {
    await pump(tester, '999');
    await settle(tester);
    expect(find.text('Spot not found'), findsOneWidget);
  });

  testWidgets('edit persists changes', (tester) async {
    final saved = (await tester.runAsync(() => repo.create(spot())))!;
    await pump(tester, '${saved.id}');
    await settle(tester);
    await tester.tap(find.byKey(SpotDetailScreen.editKey));
    await tester.pump(const Duration(milliseconds: 500));
    await tester.enterText(find.widgetWithText(TextField, 'Title'), 'New name');
    await tester.enterText(find.widgetWithText(TextField, 'Tag'), 'Library');
    await tester.enterText(find.widgetWithText(TextField, 'Notes'), 'Loud fan');
    await tester.tap(find.text('Save'));
    await tester.pump(const Duration(milliseconds: 500));
    await settle(tester);

    final stored = (await tester.runAsync(() => repo.getById(saved.id!)))!;
    expect(stored.title, 'New name');
    expect(stored.tag, const SpotTag('Library'));
    expect(stored.notes, 'Loud fan');
    expect(find.text('Loud fan'), findsOneWidget);
    expect(
      find.descendant(
        of: find.byType(AeroTopBar),
        matching: find.text('NEW NAME'),
      ),
      findsOneWidget,
    );
    expect(find.text('QUIET CORNER'), findsNothing);
    expect(find.textContaining('New name'), findsNothing);
    expect(find.textContaining('Quiet corner'), findsNothing);
  });

  testWidgets('shows the title only in the header bar', (tester) async {
    final saved = (await tester.runAsync(() => repo.create(spot())))!;
    await pump(tester, '${saved.id}');
    await settle(tester);
    expect(
      find.descendant(
        of: find.byType(AeroTopBar),
        matching: find.text('QUIET CORNER'),
      ),
      findsOneWidget,
    );
    expect(find.text('QUIET CORNER'), findsOneWidget);
    expect(
      find.descendant(
        of: find.byKey(SpotDetailScreen.faceplateKey),
        matching: find.textContaining(
          RegExp('quiet corner', caseSensitive: false),
        ),
      ),
      findsNothing,
    );
  });

  testWidgets('delete asks for confirmation, removes the spot and pops', (
    tester,
  ) async {
    final saved = (await tester.runAsync(() => repo.create(spot())))!;
    await pump(tester, '${saved.id}');
    await settle(tester);

    await tester.tap(find.byKey(SpotDetailScreen.deleteKey));
    await tester.pump(const Duration(milliseconds: 500));
    await tester.tap(find.text('Cancel'));
    await tester.pump(const Duration(milliseconds: 500));
    expect(await tester.runAsync(() => repo.getById(saved.id!)), isNotNull);

    await tester.tap(find.byKey(SpotDetailScreen.deleteKey));
    await tester.pump(const Duration(milliseconds: 500));
    await tester.tap(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.text('Delete'),
      ),
    );
    await tester.pump(const Duration(milliseconds: 500));
    await settle(tester);

    expect(await tester.runAsync(() => repo.getById(saved.id!)), isNull);
    expect(find.text('open'), findsOneWidget);
  });

  testWidgets('uses the Aero header with the spot title and a back key', (
    tester,
  ) async {
    final saved = (await tester.runAsync(() => repo.create(spot())))!;
    await pump(tester, '${saved.id}');
    await settle(tester);
    expect(find.byType(AppBar), findsNothing);
    expect(find.byType(AeroTopBar), findsOneWidget);
    expect(find.text('QUIET CORNER'), findsOneWidget);
    expect(find.byKey(SpotDetailScreen.editKey), findsOneWidget);
    expect(find.byKey(SpotDetailScreen.deleteKey), findsOneWidget);

    await tester.tap(find.byKey(AeroTopBar.backKeyKey));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('open'), findsOneWidget);
  });

  testWidgets('not-found state uses the Aero header', (tester) async {
    await pump(tester, 'abc');
    expect(find.byType(AppBar), findsNothing);
    expect(find.text('SPOT'), findsOneWidget);
  });

  Finder inPlate(Finder matching) => find.descendant(
    of: find.byKey(SpotDetailScreen.faceplateKey),
    matching: matching,
  );

  for (final (name, size) in const [
    ('portrait', Size(400, 1600)),
    ('landscape', Size(1000, 600)),
  ]) {
    testWidgets('puts the whole spot view on one faceplate ($name)', (
      tester,
    ) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final saved = (await tester.runAsync(
        () => repo.create(spot(glb: 'models/a.glb', photo: 'photos/a.jpg')),
      ))!;
      await pump(tester, '${saved.id}');
      await settle(tester, photo: true);

      expect(find.byType(AeroFaceplate), findsOneWidget);
      expect(
        tester.widget(find.byKey(SpotDetailScreen.faceplateKey)),
        isA<AeroFaceplate>(),
      );
      expect(inPlate(find.text('Photo unavailable')), findsOneWidget);
      expect(inPlate(find.text('STUDY')), findsOneWidget);
      expect(inPlate(find.text('2025-03-04 05:06')), findsOneWidget);
      expect(
        inPlate(
          find.descendant(
            of: find.byKey(SpotDetailScreen.notesWellKey),
            matching: find.text('Near the window'),
          ),
        ),
        findsOneWidget,
      );
      expect(inPlate(find.byKey(SpotDetailScreen.avgNoiseKey)), findsOneWidget);
      expect(inPlate(find.byType(EditableText)), findsNothing);
      for (final key in const [
        SpotDetailScreen.view3dKey,
        SpotDetailScreen.editKey,
        SpotDetailScreen.deleteKey,
      ]) {
        expect(inPlate(find.byKey(key)), findsOneWidget);
      }
      expect(find.text('Quiet corner'), findsNothing);

      // Top to bottom in portrait; in landscape the photo is a left column.
      final photo = tester.getRect(find.text('Photo unavailable'));
      final time = tester.getRect(find.text('2025-03-04 05:06'));
      final lcd = tester.getRect(find.byKey(SpotDetailScreen.avgNoiseKey));
      final edit = tester.getRect(find.byKey(SpotDetailScreen.editKey));
      if (name == 'portrait') {
        expect(photo.bottom, lessThan(time.top));
      } else {
        expect(photo.right, lessThan(time.left));
      }
      expect(time.bottom, lessThan(lcd.top));
      expect(lcd.bottom, lessThan(edit.top));

      expect(find.byType(GlassPanel), findsNothing);
      expect(find.byType(Chip), findsNothing);
      expect(find.byType(GelButton), findsNothing);
    });
  }

  testWidgets('stretches the AVG NOISE LCD to the faceplate content width', (
    tester,
  ) async {
    for (final size in const [Size(320, 640), Size(640, 320)]) {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final saved = (await tester.runAsync(() => repo.create(spot())))!;
      await pump(tester, '${saved.id}');
      await settle(tester);

      final plate = tester.getRect(find.byKey(SpotDetailScreen.faceplateKey));
      final lcd = tester.getRect(find.byKey(SpotDetailScreen.avgNoiseKey));
      // AeroFaceplate pads its content by 16 on each side.
      expect(lcd.width, moreOrLessEquals(plate.width - 32));
      expect(lcd.left, moreOrLessEquals(plate.left + 16));
    }
  });

  testWidgets('omits the LCD without an average level', (tester) async {
    final saved = (await tester.runAsync(
      () => repo.create(
        Spot(
          title: 'No level',
          latitude: 1,
          longitude: 2,
          createdAt: DateTime(2025, 3, 4, 5, 6),
        ),
      ),
    ))!;
    await pump(tester, '${saved.id}');
    await settle(tester);
    expect(find.byType(AeroLcdDisplay), findsNothing);
    expect(find.byKey(SpotDetailScreen.tagLabelKey), findsNothing);
    expect(find.byKey(SpotDetailScreen.notesWellKey), findsNothing);
    expect(find.byKey(SpotDetailScreen.editKey), findsOneWidget);
  });

  testWidgets('hides the tag when it repeats the title', (tester) async {
    final saved = (await tester.runAsync(
      () => repo.create(spot(title: 'outdoors ', tag: SpotTag.outdoors)),
    ))!;
    await pump(tester, '${saved.id}');
    await settle(tester);
    expect(find.byKey(SpotDetailScreen.tagLabelKey), findsNothing);
    // The header shows the title; the body repeats neither title nor tag.
    expect(
      inPlate(find.textContaining(RegExp('outdoors', caseSensitive: false))),
      findsNothing,
    );
    expect(
      find.descendant(
        of: find.byType(AeroTopBar),
        matching: find.textContaining('OUTDOORS'),
      ),
      findsOneWidget,
    );
  });

  testWidgets('shows a different tag as an uppercase label in the body', (
    tester,
  ) async {
    final saved = (await tester.runAsync(
      () => repo.create(spot(title: 'Bench', tag: SpotTag.outdoors)),
    ))!;
    await pump(tester, '${saved.id}');
    await settle(tester);
    expect(find.text('Bench'), findsNothing);
    expect(
      find.descendant(
        of: find.byType(AeroTopBar),
        matching: find.text('BENCH'),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: find.byKey(SpotDetailScreen.tagLabelKey),
        matching: find.text('OUTDOORS'),
      ),
      findsOneWidget,
    );
    expect(find.text('Outdoors'), findsNothing);
  });

  testWidgets('actions are hardware keys with equal EDIT and DELETE cells', (
    tester,
  ) async {
    final saved = (await tester.runAsync(
      () => repo.create(spot(glb: 'models/a.glb')),
    ))!;
    await pump(tester, '${saved.id}');
    await settle(tester);

    final labels = {
      SpotDetailScreen.view3dKey: 'VIEW 3D',
      SpotDetailScreen.editKey: 'EDIT',
      SpotDetailScreen.deleteKey: 'DELETE',
    };
    for (final MapEntry(:key, :value) in labels.entries) {
      final widget = tester.widget(find.byKey(key));
      expect(widget, isA<AeroHardwareKey>());
      expect((widget as AeroHardwareKey).label, value);
    }
    final view3d = tester.getRect(find.byKey(SpotDetailScreen.view3dKey));
    final edit = tester.getRect(find.byKey(SpotDetailScreen.editKey));
    final delete = tester.getRect(find.byKey(SpotDetailScreen.deleteKey));
    expect(edit.size.width, moreOrLessEquals(delete.size.width));
    expect(edit.size.height, moreOrLessEquals(delete.size.height));
    expect(edit.top, moreOrLessEquals(delete.top));
    expect(edit.right, lessThan(delete.left));
    expect(view3d.bottom, lessThanOrEqualTo(edit.top));
    expect(view3d.left, moreOrLessEquals(edit.left));
    expect(view3d.right, moreOrLessEquals(delete.right));

    await tester.tap(find.byKey(SpotDetailScreen.editKey));
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('Edit spot'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pump(const Duration(milliseconds: 500));

    await tester.tap(find.byKey(SpotDetailScreen.deleteKey));
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('Delete spot?'), findsOneWidget);
  });

  for (final size in const [Size(320, 640), Size(640, 320)]) {
    testWidgets('no overflow at ${size.width.toInt()}x${size.height.toInt()} '
        'with 1.3x text', (tester) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final saved = (await tester.runAsync(
        () =>
            repo.create(spot(glb: 'models/a.glb', photo: 'photos/missing.jpg')),
      ))!;
      await pump(tester, '${saved.id}', textScale: 1.3);
      await settle(tester, photo: true);
      expect(find.text('VIEW 3D'), findsOneWidget);
      expect(find.text('41.2'), findsOneWidget);
      expect(find.text('Photo unavailable'), findsOneWidget);
      expect(tester.takeException(), isNull);

      await tester.ensureVisible(find.byKey(SpotDetailScreen.editKey));
      await tester.pump();
      await tester.tap(find.byKey(SpotDetailScreen.editKey));
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.text('Edit spot'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.tap(find.text('Cancel'));
      await tester.pump(const Duration(milliseconds: 500));

      await tester.ensureVisible(find.byKey(SpotDetailScreen.deleteKey));
      await tester.pump();
      await tester.tap(find.byKey(SpotDetailScreen.deleteKey));
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.text('Delete spot?'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  for (final size in const [Size(320, 640), Size(640, 320)]) {
    for (var mask = 0; mask < 8; mask++) {
      final withPhoto = mask & 1 != 0;
      final withNotes = mask & 2 != 0;
      final withScan = mask & 4 != 0;
      testWidgets('no overflow at ${size.width.toInt()}x${size.height.toInt()} '
          'with 1.3x text, photo: $withPhoto, notes: $withNotes, '
          'scan: $withScan', (tester) async {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        final saved = (await tester.runAsync(
          () => repo.create(
            spot(
              glb: withScan ? 'models/a.glb' : null,
              photo: withPhoto ? 'photos/missing.jpg' : null,
              notes: withNotes
                  ? 'A long note about the fan noise near the window '
                        'that wraps over several lines.'
                  : null,
            ),
          ),
        ))!;
        await pump(tester, '${saved.id}', textScale: 1.3);
        await settle(tester, photo: withPhoto);
        expect(tester.takeException(), isNull);
        expect(find.byType(AeroFaceplate), findsOneWidget);
        expect(
          inPlate(find.text('Photo unavailable')),
          withPhoto ? findsOneWidget : findsNothing,
        );
        expect(
          find.byKey(SpotDetailScreen.notesWellKey),
          withNotes ? findsOneWidget : findsNothing,
        );
        expect(
          find.byKey(SpotDetailScreen.view3dKey),
          withScan ? findsOneWidget : findsNothing,
        );
        expect(inPlate(find.byKey(SpotDetailScreen.deleteKey)), findsOneWidget);
        expect(find.text('Quiet corner'), findsNothing);
        await tester.ensureVisible(find.byKey(SpotDetailScreen.deleteKey));
        await tester.pump();
        expect(tester.takeException(), isNull);
      });
    }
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

  Finder photoFrame() => find.byKey(SpotDetailScreen.photoFrameKey);

  Finder decodedPhoto() =>
      find.descendant(of: photoFrame(), matching: find.byType(RawImage));

  Finder placeholder() => find.descendant(
    of: photoFrame(),
    matching: find.byKey(SpotDetailScreen.photoPlaceholderKey),
  );

  /// Lets real IO run until the spot (and so the photo frame) has loaded.
  Future<void> waitForFrame(WidgetTester tester) async {
    for (var i = 0; i < 100; i++) {
      if (photoFrame().evaluate().isNotEmpty) return;
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await tester.pump();
    }
    fail('The photo frame never appeared');
  }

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

  /// Width the photo frame should span: the plate content width in
  /// portrait, the left column in the wide layout (12 px column gap).
  double expectedFrameWidth(WidgetTester tester, {required bool wide}) {
    final plate = tester.getRect(find.byKey(SpotDetailScreen.faceplateKey));
    // AeroFaceplate pads its content by 16 on each side.
    final content = plate.width - 32;
    return wide ? (content - 12) / 2 : content;
  }

  /// Checks the frame spans [expectedFrameWidth] and its content (inside
  /// the 3 px bezel) has [aspectRatio] (width / height).
  void expectFrame(
    WidgetTester tester, {
    required bool wide,
    required double aspectRatio,
  }) {
    final plate = tester.getRect(find.byKey(SpotDetailScreen.faceplateKey));
    final frame = tester.getRect(photoFrame());
    expect(frame.left, moreOrLessEquals(plate.left + 16));
    expect(
      frame.width,
      moreOrLessEquals(expectedFrameWidth(tester, wide: wide)),
    );
    expect(
      (frame.width - 6) / (frame.height - 6),
      moreOrLessEquals(aspectRatio, epsilon: 0.02),
    );
  }

  for (final (size, wide) in const [
    (Size(320, 640), false),
    (Size(640, 320), true),
  ]) {
    final label = '${size.width.toInt()}x${size.height.toInt()}';
    for (final (name, w, h) in const [
      ('landscape.png', 400, 300),
      ('portrait.png', 300, 400),
    ]) {
      testWidgets('a $w x $h photo is shown uncropped at full width at '
          '$label with 1.3x text', (tester) async {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        final path = await writePng(tester, name, w, h);
        final saved = (await tester.runAsync(
          () => repo.create(spot(photo: path)),
        ))!;
        await pump(tester, '${saved.id}', textScale: 1.3);
        await waitForFrame(tester);

        // A 4:3 placeholder holds the space until the image has decoded.
        expect(placeholder(), findsOneWidget);
        expect(find.byIcon(Icons.photo_camera), findsOneWidget);
        expectFrame(tester, wide: wide, aspectRatio: 4 / 3);

        await waitForPhoto(tester);
        expect(placeholder(), findsNothing);
        expectFrame(tester, wide: wide, aspectRatio: w / h);
        final image = tester.widget<Image>(
          find.descendant(of: photoFrame(), matching: find.byType(Image)),
        );
        expect(image.fit, BoxFit.fitWidth);

        // Decoded at the displayed width.
        final frame = tester.getRect(photoFrame());
        final decoded = tester.widget<RawImage>(decodedPhoto()).image!;
        expect(decoded.width, (frame.width - 6).round().clamp(0, w));
        expect(inPlate(photoFrame()), findsOneWidget);

        await tester.ensureVisible(find.byKey(SpotDetailScreen.deleteKey));
        await tester.pump();
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('a missing photo file shows a 4:3 "Photo unavailable" '
        'placeholder at full width at $label with 1.3x text', (tester) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final saved = (await tester.runAsync(
        () => repo.create(spot(photo: 'photos/missing.jpg')),
      ))!;
      await pump(tester, '${saved.id}', textScale: 1.3);
      await settle(tester, photo: true);

      expect(
        find.descendant(
          of: placeholder(),
          matching: find.text('Photo unavailable'),
        ),
        findsOneWidget,
      );
      expectFrame(tester, wide: wide, aspectRatio: 4 / 3);
      expect(tester.takeException(), isNull);
    });
  }
}
