import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mobile/core/theme/asf_theme.dart';
import 'package:mobile/core/theme/widgets/aero_slider.dart';
import 'package:mobile/core/theme/widgets/aero_toggle.dart';
import 'package:mobile/core/theme/widgets/glass_panel.dart';
import 'package:mobile/features/map/domain/map_filter.dart';
import 'package:mobile/features/map/presentation/filter_providers.dart';
import 'package:mobile/features/map/presentation/filter_sheet.dart';
import 'package:mobile/features/spots/domain/spot_tag.dart';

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
  return container;
}

void main() {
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

      // Long state: every pill on and a numeric limit.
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
