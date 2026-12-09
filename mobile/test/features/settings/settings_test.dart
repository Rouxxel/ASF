import 'package:flutter/gestures.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mobile/core/theme/asf_theme.dart';
import 'package:mobile/core/theme/motion.dart';
import 'package:mobile/core/theme/widgets/aero_background.dart';
import 'package:mobile/core/theme/widgets/aero_rotary_knob.dart';
import 'package:mobile/core/theme/widgets/aero_slider.dart';
import 'package:mobile/core/theme/widgets/aero_toggle.dart';
import 'package:mobile/core/theme/widgets/aero_top_bar.dart';
import 'package:mobile/core/theme/widgets/glass_panel.dart';
import 'package:mobile/features/map/domain/db_color_scale.dart';
import 'package:mobile/features/map/domain/map_palette.dart';
import 'package:mobile/features/settings/data/settings_repository.dart';
import 'package:mobile/features/settings/presentation/settings_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<ProviderContainer> pumpSettings(
  WidgetTester tester, {
  Size size = const Size(320, 640),
  double textScale = 1,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final container = ProviderContainer(
    overrides: [aeroMotionEnabledProvider.overrideWithValue(false)],
  );
  addTearDown(container.dispose);
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: MaterialApp(
        theme: asfTheme(),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(textScale)),
          child: child!,
        ),
        home: const SettingsScreen(),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return container;
}

AeroToggle toggleFor(WidgetTester tester, String key) =>
    tester.widget<AeroToggle>(find.byKey(ValueKey(key)));

Future<void> tapVisible(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets('uses the hardware header bar and the Aero background', (
    tester,
  ) async {
    await pumpSettings(tester);
    expect(find.byType(AppBar), findsNothing);
    expect(find.byType(AeroTopBar), findsOneWidget);
    expect(find.text('SETTINGS'), findsOneWidget);
    expect(find.byType(AeroBackground), findsOneWidget);
  });

  testWidgets('defaults to 1 GB', (tester) async {
    final container = await pumpSettings(tester);
    expect(container.read(storageThresholdBytesProvider).value, bytesPerGb);
    expect(toggleFor(tester, 'threshold-$bytesPerGb').value, isTrue);
    for (final option in storageThresholdOptions) {
      if (option == bytesPerGb) continue;
      expect(toggleFor(tester, 'threshold-$option').value, isFalse);
    }
  });

  testWidgets('shows all options and loads a stored value', (tester) async {
    SharedPreferences.setMockInitialValues({
      SettingsRepository.storageThresholdKey: 2 * bytesPerGb,
    });
    await pumpSettings(tester);
    expect(find.text('500 MB'), findsOneWidget);
    expect(find.text('1 GB'), findsOneWidget);
    expect(find.text('2 GB'), findsOneWidget);
    expect(find.text('5 GB'), findsOneWidget);
    expect(toggleFor(tester, 'threshold-${2 * bytesPerGb}').value, isTrue);
    expect(toggleFor(tester, 'threshold-$bytesPerGb').value, isFalse);
  });

  testWidgets('changing the threshold persists it', (tester) async {
    final container = await pumpSettings(tester);
    await tapVisible(
      tester,
      find.byKey(ValueKey('threshold-${5 * bytesPerGb}')),
    );
    expect(container.read(storageThresholdBytesProvider).value, 5 * bytesPerGb);
    expect(toggleFor(tester, 'threshold-${5 * bytesPerGb}').value, isTrue);
    final prefs = await SharedPreferences.getInstance();
    expect(
      prefs.getInt(SettingsRepository.storageThresholdKey),
      5 * bytesPerGb,
    );
  });

  group('calibration controls', () {
    testWidgets('knob shows the stored offset', (tester) async {
      SharedPreferences.setMockInitialValues({
        SettingsRepository.micCalibrationOffsetKey: -3.5,
      });
      await pumpSettings(tester);
      final knob = tester.widget<AeroRotaryKnob>(
        find.byKey(SettingsScreen.calibrationKnobKey),
      );
      expect(knob.value, -3.5);
      expect(knob.min, minMicCalibrationOffsetDb);
      expect(knob.max, maxMicCalibrationOffsetDb);
      expect(knob.step, micCalibrationOffsetStepDb);
      expect(find.text('-3.5 dB'), findsOneWidget);
    });

    testWidgets('turning the knob updates and persists the offset', (
      tester,
    ) async {
      final container = await pumpSettings(tester);
      final knob = find.byKey(SettingsScreen.calibrationKnobKey);
      await tester.ensureVisible(knob);
      await tester.pumpAndSettle();
      // 50 px of the 200 px vertical extent is a quarter of the 20 dB range.
      final gesture = await tester.startGesture(tester.getCenter(knob));
      await tester.pump();
      for (var i = 0; i < 5; i++) {
        await gesture.moveBy(const Offset(0, -10));
        await tester.pump();
      }
      await gesture.up();
      await tester.pump(kDoubleTapTimeout);
      await tester.pumpAndSettle();
      expect(container.read(micCalibrationOffsetProvider).value, 5);
      expect(find.text('+5.0 dB'), findsOneWidget);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getDouble(SettingsRepository.micCalibrationOffsetKey), 5);
    });

    testWidgets('reset button restores 0 dB', (tester) async {
      SharedPreferences.setMockInitialValues({
        SettingsRepository.micCalibrationOffsetKey: 4.0,
      });
      final container = await pumpSettings(tester);
      expect(container.read(micCalibrationOffsetProvider).value, 4);
      await tapVisible(tester, find.byKey(SettingsScreen.calibrationResetKey));
      expect(container.read(micCalibrationOffsetProvider).value, 0);
      expect(find.text('0.0 dB'), findsOneWidget);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getDouble(SettingsRepository.micCalibrationOffsetKey), 0);
    });

    testWidgets('double-tapping the knob restores 0 dB', (tester) async {
      SharedPreferences.setMockInitialValues({
        SettingsRepository.micCalibrationOffsetKey: -2.0,
      });
      final container = await pumpSettings(tester);
      final knob = find.byKey(SettingsScreen.calibrationKnobKey);
      await tester.ensureVisible(knob);
      await tester.pumpAndSettle();
      await tester.tap(knob);
      await tester.pump(const Duration(milliseconds: 50));
      await tester.tap(knob);
      await tester.pumpAndSettle();
      expect(container.read(micCalibrationOffsetProvider).value, 0);
    });
  });

  testWidgets('visualizer mode pills update and persist the mode', (
    tester,
  ) async {
    final container = await pumpSettings(tester);
    expect(toggleFor(tester, 'visualizer-spectrum').value, isTrue);
    expect(toggleFor(tester, 'visualizer-levelHistory').value, isFalse);

    await tapVisible(
      tester,
      find.byKey(const ValueKey('visualizer-levelHistory')),
    );
    expect(
      container.read(visualizerModeProvider).value,
      VisualizerMode.levelHistory,
    );
    expect(toggleFor(tester, 'visualizer-levelHistory').value, isTrue);
    expect(toggleFor(tester, 'visualizer-spectrum').value, isFalse);
    final prefs = await SharedPreferences.getInstance();
    expect(
      prefs.getString(SettingsRepository.visualizerModeKey),
      VisualizerMode.levelHistory.name,
    );

    await tapVisible(tester, find.byKey(const ValueKey('visualizer-spectrum')));
    expect(
      container.read(visualizerModeProvider).value,
      VisualizerMode.spectrum,
    );
  });

  testWidgets('About card shows the brand mark, attribution and licenses', (
    tester,
  ) async {
    await pumpSettings(tester);
    final mark = find.descendant(
      of: find.byKey(SettingsScreen.brandMarkKey),
      matching: find.byType(Image),
    );
    expect(mark, findsOneWidget);
    expect(
      (tester.widget<Image>(mark).image as AssetImage).assetName,
      SettingsScreen.brandMarkAsset,
    );
    expect(
      find.textContaining('\u00a9 OpenStreetMap contributors'),
      findsOneWidget,
    );
    expect(find.textContaining('documentation/ASSETS.md'), findsOneWidget);
    expect(find.text('Open-source licenses'), findsOneWidget);
  });

  group('layout', () {
    const tolerance = 0.5;

    Rect rectOf(WidgetTester tester, Finder finder) => tester.getRect(finder);

    /// Content rect of the glass panel around [finder] (panel minus its 1 px
    /// rim and 16 px padding).
    Rect panelContent(WidgetTester tester, Finder finder) {
      final panel = find.ancestor(
        of: finder,
        matching: find.byType(GlassPanel),
      );
      return tester.getRect(panel.first).deflate(17);
    }

    void expectFullWidth(WidgetTester tester, Finder finder) {
      final rect = rectOf(tester, finder);
      final content = panelContent(tester, finder);
      expect(rect.left, moreOrLessEquals(content.left, epsilon: tolerance));
      expect(rect.right, moreOrLessEquals(content.right, epsilon: tolerance));
    }

    for (final size in const [Size(320, 640), Size(640, 320)]) {
      final name = '${size.width.toInt()}x${size.height.toInt()}';

      testWidgets('threshold pills form a 2-column equal grid at $name', (
        tester,
      ) async {
        await pumpSettings(tester, size: size);
        final rects = [
          for (final option in storageThresholdOptions)
            rectOf(tester, find.byKey(ValueKey('threshold-$option'))),
        ];
        expect(rects, hasLength(4));
        for (final r in rects) {
          expect(r.width, moreOrLessEquals(rects.first.width, epsilon: 0.01));
          expect(r.height, moreOrLessEquals(rects.first.height, epsilon: 0.01));
        }
        // Row 1: 500 MB | 1 GB, row 2: 2 GB | 5 GB, columns aligned.
        expect(rects[0].top, moreOrLessEquals(rects[1].top, epsilon: 0.01));
        expect(rects[2].top, moreOrLessEquals(rects[3].top, epsilon: 0.01));
        expect(rects[2].top, greaterThan(rects[0].bottom));
        expect(rects[0].left, moreOrLessEquals(rects[2].left, epsilon: 0.01));
        expect(rects[1].left, moreOrLessEquals(rects[3].left, epsilon: 0.01));
        // The grid fills the panel width.
        final content = panelContent(
          tester,
          find.byKey(SettingsScreen.thresholdGridKey),
        );
        expect(
          rects[0].left,
          moreOrLessEquals(content.left, epsilon: tolerance),
        );
        expect(
          rects[1].right,
          moreOrLessEquals(content.right, epsilon: tolerance),
        );
      });

      testWidgets('map presets form a 2-column equal grid at $name', (
        tester,
      ) async {
        await pumpSettings(tester, size: size);
        final rects = [
          for (final preset in MapPalettePreset.values)
            rectOf(tester, find.byKey(SettingsScreen.mapPresetKey(preset))),
        ];
        for (var i = 0; i < rects.length; i++) {
          expect(
            rects[i].width,
            moreOrLessEquals(rects.first.width, epsilon: 0.01),
          );
          expect(
            rects[i].left,
            moreOrLessEquals(rects[i % 2].left, epsilon: 0.01),
          );
        }
        expect(rects[1].left, greaterThan(rects[0].right));
        expect(rects[2].top, greaterThan(rects[0].bottom));
      });

      testWidgets('knob is centred and reset spans the panel at $name', (
        tester,
      ) async {
        await pumpSettings(tester, size: size);
        final knob = find.byKey(SettingsScreen.calibrationKnobKey);
        final panel = tester.getRect(
          find.ancestor(of: knob, matching: find.byType(GlassPanel)).first,
        );
        expect(
          tester.getCenter(knob).dx,
          moreOrLessEquals(panel.center.dx, epsilon: tolerance),
        );
        expectFullWidth(tester, find.byKey(SettingsScreen.calibrationResetKey));
      });

      testWidgets('licenses button spans the About card at $name', (
        tester,
      ) async {
        await pumpSettings(tester, size: size);
        final licenses = find.byKey(SettingsScreen.licensesKey);
        expect(
          find.descendant(
            of: licenses,
            matching: find.text('Open-source licenses'),
          ),
          findsOneWidget,
        );
        expectFullWidth(tester, licenses);
        expectFullWidth(tester, find.byKey(SettingsScreen.mapResetKey));
      });
    }
  });

  for (final size in const [Size(320, 640), Size(640, 320)]) {
    testWidgets('no overflow at ${size.width.toInt()}x${size.height.toInt()} '
        'with 1.3x text', (tester) async {
      SharedPreferences.setMockInitialValues({
        SettingsRepository.micCalibrationOffsetKey: -10.0,
        SettingsRepository.visualizerModeKey: VisualizerMode.levelHistory.name,
      });
      await pumpSettings(tester, size: size, textScale: 1.3);
      expect(tester.takeException(), isNull);
      // Scroll through the whole screen so every section is laid out.
      await tester.ensureVisible(find.byKey(SettingsScreen.mapResetKey));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await tester.ensureVisible(find.text('Open-source licenses'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text('Open-source licenses'), findsOneWidget);

      // The custom color sheet fits too.
      await tapVisible(
        tester,
        find.byKey(SettingsScreen.mapSlotKey(DbBand.red)),
      );
      expect(tester.takeException(), isNull);
      expect(find.text('Very loud color'), findsOneWidget);
      await tester.ensureVisible(find.byKey(SettingsScreen.mapApplyKey));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });
  }

  group('map colors section', () {
    MapPalette palette(ProviderContainer container) =>
        container.read(mapPaletteProvider);

    testWidgets('shows the presets, the preview and the note', (tester) async {
      await pumpSettings(tester);
      expect(find.text('MAP COLORS'), findsOneWidget);
      expect(
        find.text('Applies to the heatmap and dots on Map Radar.'),
        findsOneWidget,
      );
      for (final preset in MapPalettePreset.values) {
        expect(find.byKey(SettingsScreen.mapPresetKey(preset)), findsOneWidget);
        expect(find.text(preset.label), findsOneWidget);
      }
      expect(
        tester
            .widget<AeroToggle>(
              find.byKey(
                SettingsScreen.mapPresetKey(MapPalettePreset.standard),
              ),
            )
            .value,
        isTrue,
      );
      final preview = find.byKey(SettingsScreen.mapPreviewKey);
      for (final label in ['Quiet', 'Loud', '< 45', '45-65', '65-80', '80+']) {
        expect(
          find.descendant(of: preview, matching: find.text(label)),
          findsOneWidget,
        );
      }
      for (final label in ['QUIET', 'MODERATE', 'LOUD', 'VERY LOUD']) {
        expect(find.text(label), findsOneWidget);
      }
    });

    testWidgets('preview strip shows the active palette colors', (
      tester,
    ) async {
      SharedPreferences.setMockInitialValues({
        SettingsRepository.mapPalettePresetKey: 'thermal',
      });
      await pumpSettings(tester);
      final colors = tester
          .widgetList<ColoredBox>(
            find.descendant(
              of: find.byKey(SettingsScreen.mapPreviewKey),
              matching: find.byType(ColoredBox),
            ),
          )
          .map((b) => b.color)
          .toList();
      expect(colors, MapPalette.thermal.colors);
    });

    testWidgets('tapping a preset updates the map palette', (tester) async {
      final container = await pumpSettings(tester);
      expect(palette(container), MapPalette.standard);
      for (final preset in [
        MapPalettePreset.thermal,
        MapPalettePreset.colorblindSafe,
        MapPalettePreset.monoCrimson,
      ]) {
        await tapVisible(
          tester,
          find.byKey(SettingsScreen.mapPresetKey(preset)),
        );
        expect(palette(container), preset.palette);
        expect(
          tester
              .widget<AeroToggle>(
                find.byKey(SettingsScreen.mapPresetKey(preset)),
              )
              .value,
          isTrue,
        );
      }
      final prefs = await SharedPreferences.getInstance();
      expect(
        prefs.getString(SettingsRepository.mapPalettePresetKey),
        'mono_crimson',
      );
    });

    testWidgets('picking a swatch for a slot stores it and selects Custom', (
      tester,
    ) async {
      SharedPreferences.setMockInitialValues({
        SettingsRepository.mapPalettePresetKey: 'thermal',
      });
      final container = await pumpSettings(tester);
      await tapVisible(
        tester,
        find.byKey(SettingsScreen.mapSlotKey(DbBand.orange)),
      );
      expect(find.text('Loud color'), findsOneWidget);
      await tapVisible(tester, find.byKey(SettingsScreen.mapSwatchKey(8)));
      await tapVisible(tester, find.byKey(SettingsScreen.mapApplyKey));
      expect(find.text('Loud color'), findsNothing);

      final expected = MapPalette.standard.withBand(
        DbBand.orange,
        mapColorSwatches[8],
      );
      final settings = container.read(mapPaletteSettingsProvider).value!;
      expect(settings.preset, MapPalettePreset.custom);
      expect(settings.custom, expected);
      expect(palette(container), expected);
      expect(
        tester
            .widget<AeroToggle>(
              find.byKey(SettingsScreen.mapPresetKey(MapPalettePreset.custom)),
            )
            .value,
        isTrue,
      );
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString(SettingsRepository.mapPalettePresetKey), 'custom');
      expect(prefs.getStringList(SettingsRepository.mapPaletteCustomKey), [
        for (final v in expected.toArgb()) '$v',
      ]);
    });

    testWidgets('the hue slider fine-tunes the slot color', (tester) async {
      final container = await pumpSettings(tester);
      await tapVisible(
        tester,
        find.byKey(SettingsScreen.mapSlotKey(DbBand.green)),
      );
      final slider = find.byKey(SettingsScreen.mapHueSliderKey);
      await tester.ensureVisible(slider);
      await tester.pumpAndSettle();
      tester.widget<AeroSlider>(slider).onChanged!(200);
      await tester.pumpAndSettle();
      expect(tester.widget<AeroSlider>(slider).value, 200);
      await tapVisible(tester, find.byKey(SettingsScreen.mapApplyKey));
      expect(palette(container).colorForBand(DbBand.green), mapHueColor(200));
      expect(
        container.read(mapPaletteSettingsProvider).value!.preset,
        MapPalettePreset.custom,
      );
    });

    testWidgets('cancel leaves the palette unchanged', (tester) async {
      final container = await pumpSettings(tester);
      await tapVisible(
        tester,
        find.byKey(SettingsScreen.mapSlotKey(DbBand.red)),
      );
      await tapVisible(tester, find.byKey(SettingsScreen.mapSwatchKey(3)));
      await tapVisible(tester, find.byKey(SettingsScreen.mapCancelKey));
      expect(find.text('Very loud color'), findsNothing);
      expect(
        container.read(mapPaletteSettingsProvider).value,
        defaultMapPaletteSettings,
      );
    });

    testWidgets('reset to default restores the Default preset', (tester) async {
      SharedPreferences.setMockInitialValues({
        SettingsRepository.mapPalettePresetKey: 'custom',
        SettingsRepository.mapPaletteCustomKey: [
          for (final v in MapPalette.thermal.toArgb()) '$v',
        ],
      });
      final container = await pumpSettings(tester);
      expect(palette(container), MapPalette.thermal);
      await tapVisible(tester, find.byKey(SettingsScreen.mapResetKey));
      expect(
        container.read(mapPaletteSettingsProvider).value,
        defaultMapPaletteSettings,
      );
      expect(palette(container), MapPalette.standard);
      expect(
        tester
            .widget<AeroToggle>(
              find.byKey(
                SettingsScreen.mapPresetKey(MapPalettePreset.standard),
              ),
            )
            .value,
        isTrue,
      );
    });

    test('swatches are 24 distinct opaque colors', () {
      expect(mapColorSwatches, hasLength(24));
      expect({for (final c in mapColorSwatches) c.toARGB32()}, hasLength(24));
      expect(mapColorSwatches.every((c) => c.a == 1), isTrue);
      expect(mapHueColor(0).toARGB32(), mapColorSwatches.first.toARGB32());
    });

    test('band labels', () {
      expect(
        [for (final b in DbBand.values) mapBandRangeLabel(b)],
        ['< 45', '45-65', '65-80', '80+'],
      );
      expect(
        [for (final b in DbBand.values) mapBandSlotLabel(b)],
        ['Quiet', 'Moderate', 'Loud', 'Very loud'],
      );
    });
  });

  group('calibration offset and visualizer mode', () {
    ProviderContainer newContainer() {
      final container = ProviderContainer();
      addTearDown(container.dispose);
      return container;
    }

    test('default to 0 dB and spectrum', () async {
      final container = newContainer();
      expect(await container.read(micCalibrationOffsetProvider.future), 0);
      expect(
        await container.read(visualizerModeProvider.future),
        VisualizerMode.spectrum,
      );
    });

    test('persist across a new container', () async {
      final first = newContainer();
      await first.read(micCalibrationOffsetProvider.future);
      await first.read(visualizerModeProvider.future);
      await first.read(micCalibrationOffsetProvider.notifier).setOffset(3.5);
      await first
          .read(visualizerModeProvider.notifier)
          .setMode(VisualizerMode.levelHistory);
      expect(first.read(micCalibrationOffsetProvider).value, 3.5);
      expect(
        first.read(visualizerModeProvider).value,
        VisualizerMode.levelHistory,
      );

      final second = newContainer();
      expect(await second.read(micCalibrationOffsetProvider.future), 3.5);
      expect(
        await second.read(visualizerModeProvider.future),
        VisualizerMode.levelHistory,
      );
    });

    test('offset is clamped to -10..+10 dB', () async {
      final container = newContainer();
      final notifier = container.read(micCalibrationOffsetProvider.notifier);
      await container.read(micCalibrationOffsetProvider.future);

      await notifier.setOffset(14);
      expect(container.read(micCalibrationOffsetProvider).value, 10);
      await notifier.setOffset(-25.3);
      expect(container.read(micCalibrationOffsetProvider).value, -10);

      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getDouble(SettingsRepository.micCalibrationOffsetKey), -10);
    });

    test('offset snaps to 0.5 dB steps', () {
      expect(normalizeMicCalibrationOffset(1.2), 1.0);
      expect(normalizeMicCalibrationOffset(1.3), 1.5);
      expect(normalizeMicCalibrationOffset(-2.74), -2.5);
      expect(normalizeMicCalibrationOffset(-2.76), -3.0);
      expect(normalizeMicCalibrationOffset(-0.1), 0);
      expect(normalizeMicCalibrationOffset(9.9), 10);
      expect(normalizeMicCalibrationOffset(double.nan), 0);
    });

    test('setter snaps before persisting', () async {
      final container = newContainer();
      await container.read(micCalibrationOffsetProvider.future);
      await container
          .read(micCalibrationOffsetProvider.notifier)
          .setOffset(2.2);
      expect(container.read(micCalibrationOffsetProvider).value, 2.0);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getDouble(SettingsRepository.micCalibrationOffsetKey), 2.0);
    });

    test('out-of-range or unknown stored values are normalized', () async {
      SharedPreferences.setMockInitialValues({
        SettingsRepository.micCalibrationOffsetKey: 42.0,
        SettingsRepository.visualizerModeKey: 'bogus',
      });
      final container = newContainer();
      expect(await container.read(micCalibrationOffsetProvider.future), 10);
      expect(
        await container.read(visualizerModeProvider.future),
        VisualizerMode.spectrum,
      );
    });
  });

  group('map layer mode', () {
    ProviderContainer newContainer() {
      final container = ProviderContainer();
      addTearDown(container.dispose);
      return container;
    }

    test('defaults to both', () async {
      expect(
        await newContainer().read(mapLayerModeProvider.future),
        MapLayerMode.both,
      );
    });

    test('persists across a new container', () async {
      final first = newContainer();
      await first.read(mapLayerModeProvider.future);
      await first
          .read(mapLayerModeProvider.notifier)
          .setMode(MapLayerMode.dots);
      expect(first.read(mapLayerModeProvider).value, MapLayerMode.dots);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString(SettingsRepository.mapLayerModeKey), 'dots');

      final second = newContainer();
      expect(await second.read(mapLayerModeProvider.future), MapLayerMode.dots);
    });

    test('unknown stored value falls back to both', () async {
      SharedPreferences.setMockInitialValues({
        SettingsRepository.mapLayerModeKey: 'bogus',
      });
      expect(
        await newContainer().read(mapLayerModeProvider.future),
        MapLayerMode.both,
      );
    });
  });

  group('map palette', () {
    ProviderContainer newContainer() {
      final container = ProviderContainer();
      addTearDown(container.dispose);
      return container;
    }

    const pink = Color(0xFFFF00AA);

    test('defaults to the Default preset', () async {
      final container = newContainer();
      expect(container.read(mapPaletteProvider), MapPalette.standard);
      expect(
        await container.read(mapPaletteSettingsProvider.future),
        defaultMapPaletteSettings,
      );
      expect(container.read(mapPaletteProvider), MapPalette.standard);
    });

    test('preset persists across a new container', () async {
      final first = newContainer();
      await first.read(mapPaletteSettingsProvider.future);
      await first
          .read(mapPaletteSettingsProvider.notifier)
          .setPreset(MapPalettePreset.thermal);
      expect(first.read(mapPaletteProvider), MapPalette.thermal);
      final prefs = await SharedPreferences.getInstance();
      expect(
        prefs.getString(SettingsRepository.mapPalettePresetKey),
        'thermal',
      );

      final second = newContainer();
      final loaded = await second.read(mapPaletteSettingsProvider.future);
      expect(loaded.preset, MapPalettePreset.thermal);
      expect(second.read(mapPaletteProvider), MapPalette.thermal);
    });

    test('custom colors persist as ARGB ints and select Custom', () async {
      final first = newContainer();
      final notifier = first.read(mapPaletteSettingsProvider.notifier);
      await notifier.setCustomColor(DbBand.orange, pink);
      final expected = MapPalette.standard.withBand(DbBand.orange, pink);
      expect(
        first.read(mapPaletteSettingsProvider).value?.preset,
        MapPalettePreset.custom,
      );
      expect(first.read(mapPaletteProvider), expected);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getStringList(SettingsRepository.mapPaletteCustomKey), [
        for (final v in expected.toArgb()) '$v',
      ]);

      // Switching to a preset keeps the custom colors for later.
      await notifier.setPreset(MapPalettePreset.monoEmerald);
      expect(first.read(mapPaletteProvider), MapPalette.monoEmerald);

      final second = newContainer();
      final loaded = await second.read(mapPaletteSettingsProvider.future);
      expect(loaded.preset, MapPalettePreset.monoEmerald);
      expect(loaded.custom, expected);
      await second
          .read(mapPaletteSettingsProvider.notifier)
          .setPreset(MapPalettePreset.custom);
      expect(second.read(mapPaletteProvider), expected);
    });

    test('resetToDefault restores Default and the default colors', () async {
      final container = newContainer();
      final notifier = container.read(mapPaletteSettingsProvider.notifier);
      await notifier.setCustomColor(DbBand.red, pink);
      await notifier.resetToDefault();
      expect(
        container.read(mapPaletteSettingsProvider).value,
        defaultMapPaletteSettings,
      );
      final second = newContainer();
      expect(
        await second.read(mapPaletteSettingsProvider.future),
        defaultMapPaletteSettings,
      );
    });

    test('unknown preset id falls back to Default', () async {
      SharedPreferences.setMockInitialValues({
        SettingsRepository.mapPalettePresetKey: 'bogus',
      });
      final container = newContainer();
      expect(
        (await container.read(mapPaletteSettingsProvider.future)).preset,
        MapPalettePreset.standard,
      );
      expect(container.read(mapPaletteProvider), MapPalette.standard);
    });

    for (final (name, bad) in <(String, Object)>[
      ('too few colors', <String>['1', '2', '3']),
      ('non-numeric colors', <String>['1', '2', '3', 'x']),
      ('out-of-range colors', <String>['1', '2', '3', '-5']),
      ('a wrong type', 42),
    ]) {
      test('Custom with $name falls back to Default', () async {
        SharedPreferences.setMockInitialValues({
          SettingsRepository.mapPalettePresetKey: 'custom',
          SettingsRepository.mapPaletteCustomKey: bad,
        });
        final container = newContainer();
        expect(
          await container.read(mapPaletteSettingsProvider.future),
          defaultMapPaletteSettings,
        );
        expect(container.read(mapPaletteProvider), MapPalette.standard);
      });
    }

    test('a preset with bad custom colors keeps the preset', () async {
      SharedPreferences.setMockInitialValues({
        SettingsRepository.mapPalettePresetKey: 'mono_crimson',
        SettingsRepository.mapPaletteCustomKey: <String>['oops'],
      });
      final loaded = await newContainer().read(
        mapPaletteSettingsProvider.future,
      );
      expect(loaded.preset, MapPalettePreset.monoCrimson);
      expect(loaded.custom, MapPalette.standard);
    });
  });
}
