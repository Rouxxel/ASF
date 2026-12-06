import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mobile/core/theme/asf_theme.dart';
import 'package:mobile/core/theme/widgets/aero_segmented_switch.dart';
import 'package:mobile/core/theme/widgets/aero_slider.dart';
import 'package:mobile/core/theme/widgets/aero_toggle.dart';
import 'package:mobile/core/theme/widgets/glass_panel.dart';
import 'package:mobile/features/map/domain/map_filter.dart';
import 'package:mobile/features/map/presentation/filter_providers.dart';
import 'package:mobile/features/map/presentation/filter_sheet.dart';
import 'package:mobile/features/settings/data/settings_repository.dart';
import 'package:mobile/features/spots/domain/spot_tag.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<ProviderContainer> _pump(
  WidgetTester tester, {
  Size size = const Size(800, 1600),
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final container = ProviderContainer();
  addTearDown(container.dispose);
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: MaterialApp(
        theme: asfTheme(),
        home: const Scaffold(body: FilterSheet()),
      ),
    ),
  );
  // Let the persisted layer mode load.
  await tester.pump();
  return container;
}

MapLayerMode? _layerMode(ProviderContainer container) =>
    container.read(mapLayerModeProvider).value;

/// Asserts that the layer [label] is drawn in full: no ellipsis, no clipped
/// paragraph, only ever scaled down, and inside its segment.
void _expectLabelNotTruncated(
  WidgetTester tester,
  MapLayerMode mode,
  String label,
) {
  final segment = find.byKey(AeroSegmentedSwitch.segmentKey(mode));
  final text = find.descendant(of: segment, matching: find.text(label));
  final widget = tester.widget<Text>(text);
  expect(widget.overflow, isNot(TextOverflow.ellipsis), reason: label);
  expect(widget.maxLines, 1, reason: label);

  final paragraph = tester.renderObject<RenderParagraph>(text);
  expect(paragraph.didExceedMaxLines, isFalse, reason: label);
  expect(
    paragraph.size.width,
    greaterThanOrEqualTo(
      paragraph.getMaxIntrinsicWidth(double.infinity) - 0.01,
    ),
    reason: '$label is cut off',
  );

  final fitted = find.ancestor(of: text, matching: find.byType(FittedBox));
  expect(fitted, findsOneWidget, reason: label);
  expect(tester.widget<FittedBox>(fitted).fit, BoxFit.scaleDown);
  final box = tester.renderObject<RenderFittedBox>(fitted);
  final transform = Matrix4.identity();
  box.applyPaintTransform(box.child!, transform);
  expect(
    transform.getMaxScaleOnAxis(),
    lessThanOrEqualTo(1 + 1e-6),
    reason: label,
  );

  final segmentRect = tester.getRect(segment);
  final textRect = tester.getRect(text);
  expect(textRect.left, greaterThanOrEqualTo(segmentRect.left - 0.01));
  expect(textRect.right, lessThanOrEqualTo(segmentRect.right + 0.01));
}

const _layerLabels = {
  MapLayerMode.both: 'BOTH',
  MapLayerMode.heatmap: 'HEATMAP',
  MapLayerMode.dots: 'DOTS',
  MapLayerMode.off: 'OFF',
};

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  group('map layers', () {
    testWidgets('a MAP LAYERS subsection sits above the filters', (
      tester,
    ) async {
      await _pump(tester);
      expect(find.text('MAP LAYERS'), findsOneWidget);
      for (final label in ['BOTH', 'HEATMAP', 'DOTS', 'OFF']) {
        expect(
          find.descendant(
            of: find.byKey(FilterSheet.layerSwitchKey),
            matching: find.text(label),
          ),
          findsOneWidget,
        );
      }
      final switchRect = tester.getRect(find.byKey(FilterSheet.layerSwitchKey));
      final divider = tester.getRect(find.byKey(FilterSheet.layerDividerKey));
      expect(
        tester.getRect(find.text('MAP LAYERS')).bottom,
        lessThanOrEqualTo(switchRect.top),
      );
      expect(switchRect.bottom, lessThanOrEqualTo(divider.top));
      expect(
        divider.bottom,
        lessThanOrEqualTo(tester.getRect(find.text('Max loudness')).top),
      );
    });

    testWidgets('layer segments form a 2x2 grid', (tester) async {
      await _pump(tester);
      Rect rect(MapLayerMode mode) =>
          tester.getRect(find.byKey(AeroSegmentedSwitch.segmentKey(mode)));
      final both = rect(MapLayerMode.both);
      final heatmap = rect(MapLayerMode.heatmap);
      final dots = rect(MapLayerMode.dots);
      final off = rect(MapLayerMode.off);
      // Row 1: BOTH | HEATMAP; row 2: DOTS | OFF.
      expect(heatmap.top, closeTo(both.top, 0.01));
      expect(heatmap.left, greaterThan(both.right));
      expect(dots.left, closeTo(both.left, 0.01));
      expect(dots.top, greaterThan(both.bottom));
      expect(off.top, closeTo(dots.top, 0.01));
      expect(off.left, closeTo(heatmap.left, 0.01));
      for (final r in [heatmap, dots, off]) {
        expect(r.size.width, closeTo(both.size.width, 0.01));
        expect(r.size.height, closeTo(both.size.height, 0.01));
      }
    });

    testWidgets('HEATMAP is not truncated at 320 dp with 1.3x text', (
      tester,
    ) async {
      tester.platformDispatcher.textScaleFactorTestValue = 1.3;
      addTearDown(tester.platformDispatcher.clearAllTestValues);
      await _pump(tester, size: const Size(320, 640));
      await tester.tap(
        find.byKey(AeroSegmentedSwitch.segmentKey(MapLayerMode.heatmap)),
      );
      await tester.pump();
      expect(tester.takeException(), isNull);
      for (final MapEntry(key: mode, value: label) in _layerLabels.entries) {
        _expectLabelNotTruncated(tester, mode, label);
      }
    });

    testWidgets('shows the persisted mode', (tester) async {
      SharedPreferences.setMockInitialValues({
        SettingsRepository.mapLayerModeKey: MapLayerMode.dots.name,
      });
      await _pump(tester);
      final toggle = tester.widget<AeroSegmentedSwitch<MapLayerMode>>(
        find.byKey(FilterSheet.layerSwitchKey),
      );
      expect(toggle.value, MapLayerMode.dots);
    });

    testWidgets('tapping a segment sets and persists the mode', (tester) async {
      final container = await _pump(tester);
      expect(_layerMode(container), MapLayerMode.both);
      for (final mode in [
        MapLayerMode.off,
        MapLayerMode.dots,
        MapLayerMode.heatmap,
      ]) {
        await tester.tap(find.byKey(AeroSegmentedSwitch.segmentKey(mode)));
        await tester.pump();
        expect(_layerMode(container), mode);
        final toggle = tester.widget<AeroSegmentedSwitch<MapLayerMode>>(
          find.byKey(FilterSheet.layerSwitchKey),
        );
        expect(toggle.value, mode);
      }
      expect(
        await const SettingsRepository().loadMapLayerMode(),
        MapLayerMode.heatmap,
      );
    });

    testWidgets('Reset leaves the layer mode unchanged', (tester) async {
      final container = await _pump(tester);
      await tester.tap(
        find.byKey(AeroSegmentedSwitch.segmentKey(MapLayerMode.dots)),
      );
      container.read(mapFilterProvider.notifier).toggleWindow(TimeWindow.night);
      await tester.pump();

      await tester.tap(find.byKey(const Key('filter-reset')));
      await tester.pump();
      expect(container.read(mapFilterProvider), MapFilter());
      expect(_layerMode(container), MapLayerMode.dots);
    });
  });

  testWidgets('slider updates maxDb and the top end means off', (tester) async {
    final container = await _pump(tester);
    expect(find.text('Off'), findsOneWidget);

    final slider = find.byKey(const Key('filter-max-db'));
    final rect = tester.getRect(slider);
    // Drag from the far right (100) to roughly the middle.
    await tester.dragFrom(
      Offset(rect.right - 24, rect.center.dy),
      Offset(-rect.width / 2, 0),
    );
    await tester.pump();
    final maxDb = container.read(mapFilterProvider).maxDb;
    expect(maxDb, isNotNull);
    expect(maxDb, inInclusiveRange(filterMinDb, filterMaxDb - 1));
    expect(find.text('${maxDb!.round()} dB'), findsOneWidget);

    container.read(mapFilterProvider.notifier).setMaxDb(null);
    await tester.pump();
    expect(find.text('Off'), findsOneWidget);
  });

  testWidgets('chips toggle windows and tags', (tester) async {
    final container = await _pump(tester);

    await tester.tap(find.byKey(const Key('filter-window-night')));
    await tester.tap(find.byKey(const Key('filter-tag-Cafe')));
    await tester.pump();
    var filter = container.read(mapFilterProvider);
    expect(filter.windows, {TimeWindow.night});
    expect(filter.tags, {'Cafe'});

    await tester.tap(find.byKey(const Key('filter-window-night')));
    await tester.tap(find.byKey(const Key('filter-tag-Cafe')));
    await tester.pump();
    filter = container.read(mapFilterProvider);
    expect(filter.windows, isEmpty);
    expect(filter.tags, isEmpty);
  });

  testWidgets('reset restores the empty filter', (tester) async {
    final container = await _pump(tester);
    container.read(mapFilterProvider.notifier)
      ..setMaxDb(55)
      ..toggleWindow(TimeWindow.morning)
      ..toggleTag('Study');
    await tester.pump();
    expect(container.read(mapFilterProvider).isActive, isTrue);

    await tester.tap(find.byKey(const Key('filter-reset')));
    await tester.pump();
    expect(container.read(mapFilterProvider), MapFilter());
  });

  testWidgets('showFilterSheet opens the sheet', (tester) async {
    tester.view.physicalSize = const Size(800, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          theme: asfTheme(),
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () => showFilterSheet(context),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(find.byType(FilterSheet), findsOneWidget);
  });

  testWidgets('uses the Aero controls on a glass panel', (tester) async {
    final container = await _pump(tester);
    expect(find.byType(GlassPanel), findsOneWidget);
    expect(find.byType(Slider), findsOneWidget);
    expect(find.byKey(const Key('filter-max-db')), findsOneWidget);
    expect(
      tester.widget(find.byKey(const Key('filter-max-db'))),
      isA<AeroSlider>(),
    );
    expect(find.byType(FilterChip), findsNothing);
    expect(find.byType(AeroToggle), findsNWidgets(4 + SpotTag.presets.length));

    bool isOn(String key) =>
        tester.widget<AeroToggle>(find.byKey(Key(key))).value;
    expect(isOn('filter-window-morning'), isFalse);
    expect(isOn('filter-tag-Cafe'), isFalse);

    container.read(mapFilterProvider.notifier)
      ..toggleWindow(TimeWindow.morning)
      ..toggleTag('Cafe')
      ..setMaxDb(60);
    await tester.pump();
    expect(isOn('filter-window-morning'), isTrue);
    expect(isOn('filter-tag-Cafe'), isTrue);
    expect(
      find.descendant(
        of: find.byKey(const Key('filter-max-db-readout')),
        matching: find.text('60 dB'),
      ),
      findsOneWidget,
    );
  });

  for (final size in const [Size(320, 640), Size(640, 320)]) {
    final name = '${size.width.toInt()}x${size.height.toInt()}';

    testWidgets('no overflow at $name with 1.3x text', (tester) async {
      tester.platformDispatcher.textScaleFactorTestValue = 1.3;
      addTearDown(tester.platformDispatcher.clearAllTestValues);
      final container = await _pump(tester, size: size);
      expect(tester.takeException(), isNull);

      // Long state: every pill on, a numeric limit and the longest layer
      // label lit.
      await tester.tap(
        find.byKey(AeroSegmentedSwitch.segmentKey(MapLayerMode.heatmap)),
      );
      final notifier = container.read(mapFilterProvider.notifier)
        ..setMaxDb(100 - 1);
      for (final window in TimeWindow.values) {
        notifier.toggleWindow(window);
      }
      for (final tag in SpotTag.presets) {
        notifier.toggleTag(tag.label);
      }
      await tester.pump();
      expect(tester.takeException(), isNull);

      final reset = find.byKey(const Key('filter-reset'));
      await tester.ensureVisible(reset);
      await tester.pump();
      await tester.tap(reset);
      await tester.pump();
      expect(container.read(mapFilterProvider), MapFilter());
      expect(_layerMode(container), MapLayerMode.heatmap);
      expect(tester.takeException(), isNull);
    });

    testWidgets('modal sheet fits and dismisses at $name with 1.3x text', (
      tester,
    ) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = 1.3;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearAllTestValues);
      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            theme: asfTheme(),
            home: Scaffold(
              body: Builder(
                builder: (context) => Align(
                  alignment: Alignment.topLeft,
                  child: TextButton(
                    onPressed: () => showFilterSheet(context),
                    child: const Text('open'),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      expect(find.byType(FilterSheet), findsOneWidget);
      expect(tester.takeException(), isNull);
      final panel = tester.getRect(find.byType(GlassPanel));
      expect(panel.bottom, lessThanOrEqualTo(size.height));
      expect(panel.width, lessThanOrEqualTo(FilterSheet.maxWidth));

      if (size.height > size.width) {
        expect(panel.top, greaterThan(8));
        // The scrim above the sheet still dismisses it.
        await tester.tapAt(const Offset(4, 4));
        await tester.pumpAndSettle();
        expect(find.byType(FilterSheet), findsNothing);
      }
    });
  }
}
