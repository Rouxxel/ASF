import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mobile/core/theme/asf_theme.dart';
import 'package:mobile/features/map/domain/map_filter.dart';
import 'package:mobile/features/map/presentation/filter_providers.dart';
import 'package:mobile/features/map/presentation/filter_sheet.dart';

Future<ProviderContainer> _pump(WidgetTester tester) async {
  tester.view.physicalSize = const Size(800, 1600);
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
}
