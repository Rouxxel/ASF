import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mobile/core/theme/asf_theme.dart';
import 'package:mobile/core/theme/tokens.dart';
import 'package:mobile/core/theme/widgets/aero_hardware_key.dart';
import 'package:mobile/core/theme/widgets/aero_lcd_display.dart';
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

/// Fixed "now" for the date presets: Wednesday 9 Dec 2026, 15:30.
final _now = DateTime(2026, 12, 9, 15, 30);

Future<ProviderContainer> _pump(
  WidgetTester tester, {
  Size size = const Size(800, 1600),
  List<Override> overrides = const [],
  DateTime? now,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final clock = now ?? _now;
  final container = ProviderContainer(
    overrides: [
      filterClockProvider.overrideWithValue(() => clock),
      ...overrides,
    ],
  );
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

/// Asserts that the label of the toggle with [key] is drawn in full.
void _expectToggleNotTruncated(WidgetTester tester, Key key) {
  final text = find.descendant(
    of: find.byKey(key),
    matching: find.byType(Text),
  );
  final paragraph = tester.renderObject<RenderParagraph>(text);
  expect(paragraph.didExceedMaxLines, isFalse, reason: '$key');
  expect(
    paragraph.size.width,
    greaterThanOrEqualTo(
      paragraph.getMaxIntrinsicWidth(double.infinity) - 0.01,
    ),
    reason: '$key is cut off',
  );
}

/// Value shown by the LCD with [key].
String _lcdValue(WidgetTester tester, Key key) =>
    tester.widget<AeroLcdDisplay>(find.byKey(key)).value;

bool _isOn(WidgetTester tester, Key key) =>
    tester.widget<AeroToggle>(find.byKey(key)).value;

/// Asserts that FROM, TO and the time range LCD are shown and, unless
/// [enabled], inert and dimmed with an empty range.
void _expectTimeControls(WidgetTester tester, {required bool enabled}) {
  for (final key in [FilterSheet.timeFromKey, FilterSheet.timeToKey]) {
    expect(find.byKey(key), findsOneWidget, reason: '$key');
    final hardwareKey = tester.widget<AeroHardwareKey>(find.byKey(key));
    expect(hardwareKey.onPressed != null, enabled, reason: '$key');
    if (!enabled) expect(hardwareKey.active, isFalse, reason: '$key');
  }
  final lcd = tester.widget<AeroLcdDisplay>(find.byKey(FilterSheet.timeLcdKey));
  final dim = tester.widget<Opacity>(find.byKey(FilterSheet.timeLcdDimKey));
  expect(
    find.descendant(
      of: find.byKey(FilterSheet.timeLcdDimKey),
      matching: find.byKey(FilterSheet.timeLcdKey),
    ),
    findsOneWidget,
  );
  if (enabled) {
    expect(dim.opacity, 1);
    expect(lcd.glowColor, isNot(AsfColors.textMuted));
  } else {
    expect(dim.opacity, lessThan(1));
    expect(lcd.glowColor, AsfColors.textMuted);
    expect(lcd.value, '--:-- - --:--');
  }
}

const _windowKeys = [
  Key('filter-window-morning'),
  Key('filter-window-afternoon'),
  Key('filter-window-evening'),
  Key('filter-window-night'),
];

/// Rows of the TIME OF DAY grid: 2x2 chips, Custom range, FROM | TO.
final _timeRows = [
  [_windowKeys[0], _windowKeys[1]],
  [_windowKeys[2], _windowKeys[3]],
  [FilterSheet.customTimeKey],
  [FilterSheet.timeFromKey, FilterSheet.timeToKey],
];

/// Rows of the DATE grid: 2x2 presets, then Custom.
final _dateRows = [
  [
    FilterSheet.datePresetKey(FilterDatePreset.allTime),
    FilterSheet.datePresetKey(FilterDatePreset.last7Days),
  ],
  [
    FilterSheet.datePresetKey(FilterDatePreset.thisMonth),
    FilterSheet.datePresetKey(FilterDatePreset.thisYear),
  ],
  [FilterSheet.datePresetKey(FilterDatePreset.custom)],
];

/// Rows of the SPOT TAGS grid: two per row, an odd last tag alone.
final _tagRows = [
  for (var i = 0; i < SpotTag.presets.length; i += 2)
    [
      for (final tag in SpotTag.presets.skip(i).take(2))
        Key('filter-tag-${tag.label}'),
    ],
];

/// Rows of the MONTHS grid: three per row.
final _monthRows = [
  for (var row = 0; row < 4; row++)
    [for (var col = 1; col <= 3; col++) FilterSheet.monthKey(row * 3 + col)],
];

/// Asserts that the cells with the keys in [rows] form an aligned grid of
/// equal-width cells filling the content width (the width of the layer
/// switch), with one gap size between cells and rows. A row with fewer
/// cells spans the full width. Rows listed in [sameHeightRows] share one
/// cell height.
void _expectGrid(
  WidgetTester tester,
  List<List<Key>> rows, {
  required int columns,
  required List<int> sameHeightRows,
}) {
  Rect rect(Key key) => tester.getRect(find.byKey(key));
  final content = tester.getRect(find.byKey(FilterSheet.layerSwitchKey));
  final full = rows.firstWhere((row) => row.length == columns);
  final cellWidth = rect(full.first).width;
  final gap = rect(full[1]).left - rect(full[0]).right;
  expect(gap, greaterThan(0));
  for (var r = 0; r < rows.length; r++) {
    final cells = [for (final key in rows[r]) rect(key)];
    expect(rows[r].length, lessThanOrEqualTo(columns));
    // Fills the width, edge to edge.
    expect(cells.first.left, closeTo(content.left, 0.01), reason: 'row $r');
    expect(cells.last.right, closeTo(content.right, 0.01), reason: 'row $r');
    final width = (content.width - gap * (cells.length - 1)) / cells.length;
    for (var c = 0; c < cells.length; c++) {
      final cell = cells[c];
      expect(cell.top, closeTo(cells.first.top, 0.01), reason: 'row $r');
      expect(cell.height, closeTo(cells.first.height, 0.01), reason: 'row $r');
      expect(cell.width, closeTo(width, 0.01), reason: 'row $r col $c');
      if (rows[r].length == columns) {
        expect(cell.width, closeTo(cellWidth, 0.01), reason: 'row $r');
        expect(
          cell.left,
          closeTo(rect(full[c]).left, 0.01),
          reason: 'row $r col $c is not aligned',
        );
      }
      if (c > 0) {
        expect(cell.left - cells[c - 1].right, closeTo(gap, 0.01));
      }
    }
    if (r > 0) {
      expect(
        cells.first.top - rect(rows[r - 1].first).bottom,
        closeTo(gap, 0.01),
        reason: 'row gap above row $r',
      );
    }
  }
  final height = rect(rows[sameHeightRows.first].first).height;
  for (final r in sameHeightRows) {
    expect(rect(rows[r].first).height, closeTo(height, 0.01), reason: '$r');
  }
}

/// Time picker returning queued answers and recording the initial times.
class _FakeTimePicker {
  _FakeTimePicker(this.answers);

  final List<TimeOfDay?> answers;
  final initials = <TimeOfDay>[];

  Future<TimeOfDay?> call(BuildContext context, TimeOfDay initial) async {
    initials.add(initial);
    return answers.removeAt(0);
  }
}

/// Date range picker returning queued answers and recording its arguments.
class _FakeDateRangePicker {
  _FakeDateRangePicker(this.answers);

  final List<DateTimeRange?> answers;
  final initials = <DateTimeRange?>[];
  DateTime? firstDate;
  DateTime? lastDate;
  DateTime? currentDate;

  Future<DateTimeRange?> call(
    BuildContext context, {
    DateTimeRange? initial,
    required DateTime firstDate,
    required DateTime lastDate,
    required DateTime currentDate,
  }) async {
    initials.add(initial);
    this.firstDate = firstDate;
    this.lastDate = lastDate;
    this.currentDate = currentDate;
    return answers.removeAt(0);
  }
}

Future<void> _tap(WidgetTester tester, Key key) async {
  final finder = find.byKey(key);
  await tester.ensureVisible(finder);
  await tester.pump();
  await tester.tap(finder);
  await tester.pump();
}

void _timeDateTests() {
  testWidgets('sections are in order', (tester) async {
    await _pump(tester);
    final labels = [
      'MAP LAYERS',
      'MAX LOUDNESS',
      'TIME OF DAY',
      'DATE',
      'MONTHS',
      'DAYS',
      'SPOT TAGS',
    ];
    final tops = [for (final l in labels) tester.getRect(find.text(l)).top];
    for (var i = 1; i < tops.length; i++) {
      expect(tops[i], greaterThan(tops[i - 1]), reason: labels[i]);
    }
    expect(
      tester.getRect(find.byKey(FilterSheet.resetKey)).top,
      greaterThan(tops.last),
    );
  });

  testWidgets('section titles are uppercase', (tester) async {
    await _pump(tester);
    for (final old in ['Max loudness', 'Spot tags', 'Reset']) {
      expect(find.text(old), findsNothing, reason: old);
    }
    for (final title in [
      'MAP LAYERS',
      'MAX LOUDNESS',
      'TIME OF DAY',
      'DATE',
      'MONTHS',
      'DAYS',
      'SPOT TAGS',
    ]) {
      expect(find.text(title), findsOneWidget, reason: title);
    }
  });

  testWidgets('dividers split loudness, time and date, and tags', (
    tester,
  ) async {
    await _pump(tester);
    Rect rect(Finder finder) => tester.getRect(finder);
    final loudnessDivider = rect(find.byKey(FilterSheet.loudnessDividerKey));
    final dateDivider = rect(find.byKey(FilterSheet.dateDividerKey));
    final layerDivider = rect(find.byKey(FilterSheet.layerDividerKey));

    expect(
      layerDivider.bottom,
      lessThanOrEqualTo(rect(find.text('MAX LOUDNESS')).top),
    );
    expect(
      rect(find.byKey(const Key('filter-max-db'))).bottom,
      lessThanOrEqualTo(loudnessDivider.top),
    );
    expect(
      loudnessDivider.bottom,
      lessThanOrEqualTo(rect(find.text('TIME OF DAY')).top),
    );
    expect(
      rect(find.byKey(FilterSheet.dayKindSwitchKey)).bottom,
      lessThanOrEqualTo(dateDivider.top),
    );
    expect(
      dateDivider.bottom,
      lessThanOrEqualTo(rect(find.text('SPOT TAGS')).top),
    );

    // Same hairline style as the MAP LAYERS divider.
    final layer = tester.widget<Divider>(
      find.byKey(FilterSheet.layerDividerKey),
    );
    for (final key in [
      FilterSheet.loudnessDividerKey,
      FilterSheet.dateDividerKey,
    ]) {
      final divider = tester.widget<Divider>(find.byKey(key));
      expect(divider.color, layer.color);
      expect(divider.color, AsfColors.crimsonHairline);
      expect(divider.thickness, layer.thickness);
      expect(divider.height, layer.height);
    }
  });

  for (final size in const [Size(800, 1600), Size(320, 640), Size(640, 320)]) {
    testWidgets('RESET is a hardware key spanning the full width at '
        '${size.width.toInt()}x${size.height.toInt()}', (tester) async {
      await _pump(tester, size: size);
      final reset = find.byKey(FilterSheet.resetKey);
      expect(tester.widget(reset), isA<AeroHardwareKey>());
      expect(tester.widget<AeroHardwareKey>(reset).label, 'RESET');
      // Same width as the full-width layer switch above it.
      final resetRect = tester.getRect(reset);
      final row = tester.getRect(find.byKey(FilterSheet.layerSwitchKey));
      expect(resetRect.left, closeTo(row.left, 0.01));
      expect(resetRect.right, closeTo(row.right, 0.01));
      expect(resetRect.width, closeTo(row.width, 0.01));
    });
  }

  group('button grids', () {
    for (final (size, scale) in const [
      (Size(800, 1600), 1.0),
      (Size(320, 640), 1.3),
      (Size(640, 320), 1.3),
    ]) {
      final name =
          '${size.width.toInt()}x${size.height.toInt()} with '
          '${scale}x text';

      testWidgets('every button group is an aligned grid at $name', (
        tester,
      ) async {
        tester.platformDispatcher.textScaleFactorTestValue = scale;
        addTearDown(tester.platformDispatcher.clearAllTestValues);
        await _pump(tester, size: size);
        expect(tester.takeException(), isNull);
        _expectGrid(tester, _timeRows, columns: 2, sameHeightRows: [0, 1, 2]);
        _expectGrid(tester, _dateRows, columns: 2, sameHeightRows: [0, 1, 2]);
        _expectGrid(
          tester,
          _tagRows,
          columns: 2,
          sameHeightRows: [for (var r = 0; r < _tagRows.length; r++) r],
        );
        expect(_tagRows.last, hasLength(SpotTag.presets.length.isOdd ? 1 : 2));
        _expectGrid(
          tester,
          _monthRows,
          columns: 3,
          sameHeightRows: [0, 1, 2, 3],
        );
        // With room to spare nothing scales, so chips, presets and tags
        // also share one height across groups. (Each group scales on its
        // own when a label does not fit.)
        if (size.width >= 800) {
          final chip = tester.getRect(find.byKey(_windowKeys.first)).height;
          for (final key in [_dateRows.first.first, _tagRows.first.first]) {
            expect(tester.getRect(find.byKey(key)).height, closeTo(chip, 0.01));
          }
        }
      });

      testWidgets('time and date LCDs span the content width at $name', (
        tester,
      ) async {
        tester.platformDispatcher.textScaleFactorTestValue = scale;
        addTearDown(tester.platformDispatcher.clearAllTestValues);
        final container = await _pump(tester, size: size);
        container.read(mapFilterProvider.notifier)
          ..setTimeRange(TimeOfDayRange(startMinutes: 1320, endMinutes: 180))
          ..setDateRange(DateTime(2026, 12, 1), DateTime(2026, 12, 31));
        await tester.pump();
        expect(tester.takeException(), isNull);

        final timeGrid = tester.getRect(find.byKey(FilterSheet.timeGridKey));
        final dateGrid = tester.getRect(find.byKey(FilterSheet.dateGridKey));
        for (final key in [FilterSheet.timeLcdKey, FilterSheet.dateLcdKey]) {
          final lcd = tester.getRect(find.byKey(key));
          for (final grid in [timeGrid, dateGrid]) {
            expect(lcd.left, closeTo(grid.left, 0.01), reason: '$key');
            expect(lcd.right, closeTo(grid.right, 0.01), reason: '$key');
          }
          final value = _lcdValue(tester, key);
          final text = find.descendant(
            of: find.byKey(key),
            matching: find.text(value),
          );
          final paragraph = tester.renderObject<RenderParagraph>(text);
          expect(paragraph.didExceedMaxLines, isFalse, reason: '$key');
          expect(
            paragraph.size.width,
            greaterThanOrEqualTo(
              paragraph.getMaxIntrinsicWidth(double.infinity) - 0.01,
            ),
            reason: '$key',
          );
          final textRect = tester.getRect(text);
          // Left-aligned in the well, past the bezel and padding.
          expect(
            textRect.left,
            closeTo(lcd.left + 3 + 12, 0.5),
            reason: '$key',
          );
          expect(textRect.right, lessThanOrEqualTo(lcd.right), reason: '$key');
        }
        expect(_lcdValue(tester, FilterSheet.timeLcdKey), '22:00 - 03:00');
      });

      testWidgets('DATE LCD sits below the DATE title and above the presets '
          'at $name', (tester) async {
        tester.platformDispatcher.textScaleFactorTestValue = scale;
        addTearDown(tester.platformDispatcher.clearAllTestValues);
        final container = await _pump(tester, size: size);
        container
            .read(mapFilterProvider.notifier)
            .setDateRange(DateTime(2026, 12, 1), DateTime(2026, 12, 31));
        await tester.pump();
        expect(tester.takeException(), isNull);

        final lcdFinder = find.byKey(FilterSheet.dateLcdKey);
        expect(
          find.ancestor(
            of: lcdFinder,
            matching: find.byKey(FilterSheet.dateTitleRowKey),
          ),
          findsNothing,
        );
        final lcd = tester.getRect(lcdFinder);
        final title = tester.getRect(find.byKey(FilterSheet.dateTitleRowKey));
        expect(
          tester.getRect(find.text('DATE')).bottom,
          lessThanOrEqualTo(lcd.top),
        );
        expect(title.bottom, lessThanOrEqualTo(lcd.top));
        expect(
          lcd.bottom,
          lessThanOrEqualTo(tester.getRect(find.byKey(_dateRows[0][0])).top),
        );

        final value = _lcdValue(tester, FilterSheet.dateLcdKey);
        if (size.width >= 800) {
          expect(value, '01 Dec 2026 - 31 Dec 2026');
        } else {
          expect(
            value,
            anyOf('01 Dec 2026 - 31 Dec 2026', '01.12.26 - 31.12.26'),
          );
        }
      });
    }

    test('short day format', () {
      expect(formatFilterDayShort(DateTime(2026, 12, 1)), '01.12.26');
      expect(formatFilterDayShort(DateTime(2005, 3, 9)), '09.03.05');
      expect(formatFilterDayShort(null), '--');
    });
  });

  group('time of day', () {
    testWidgets('FROM, TO and the range LCD are always shown, inert until '
        'Custom range is on', (tester) async {
      final picker = _FakeTimePicker([const TimeOfDay(hour: 7, minute: 0)]);
      final container = await _pump(
        tester,
        overrides: [filterTimePickerProvider.overrideWithValue(picker.call)],
      );
      _expectTimeControls(tester, enabled: false);
      final from = find.byKey(FilterSheet.timeFromKey);
      await tester.ensureVisible(from);
      await tester.pump();
      await tester.tap(from, warnIfMissed: false);
      await tester.pump();
      expect(picker.initials, isEmpty);
      expect(container.read(mapFilterProvider).timeRange, isNull);

      await _tap(tester, FilterSheet.customTimeKey);
      _expectTimeControls(tester, enabled: true);
      expect(_lcdValue(tester, FilterSheet.timeLcdKey), '--:-- - --:--');
      await _tap(tester, FilterSheet.timeFromKey);
      expect(picker.initials, hasLength(1));
      expect(_lcdValue(tester, FilterSheet.timeLcdKey), '07:00 - --:--');

      await _tap(tester, FilterSheet.customTimeKey);
      _expectTimeControls(tester, enabled: false);
    });
    testWidgets('custom FROM and TO set the range and clear the chips', (
      tester,
    ) async {
      final picker = _FakeTimePicker([
        const TimeOfDay(hour: 22, minute: 0),
        const TimeOfDay(hour: 3, minute: 0),
      ]);
      final container = await _pump(
        tester,
        overrides: [filterTimePickerProvider.overrideWithValue(picker.call)],
      );
      _expectTimeControls(tester, enabled: false);

      await _tap(tester, const Key('filter-window-night'));
      expect(container.read(mapFilterProvider).windows, {TimeWindow.night});

      await _tap(tester, FilterSheet.customTimeKey);
      expect(_isOn(tester, FilterSheet.customTimeKey), isTrue);
      expect(_isOn(tester, const Key('filter-window-night')), isFalse);
      expect(container.read(mapFilterProvider).windows, isEmpty);
      expect(_lcdValue(tester, FilterSheet.timeLcdKey), '--:-- - --:--');

      await _tap(tester, FilterSheet.timeFromKey);
      expect(container.read(mapFilterProvider).timeRange, isNull);
      expect(_lcdValue(tester, FilterSheet.timeLcdKey), '22:00 - --:--');

      await _tap(tester, FilterSheet.timeToKey);
      final filter = container.read(mapFilterProvider);
      expect(
        filter.timeRange,
        TimeOfDayRange(startMinutes: 22 * 60, endMinutes: 3 * 60),
      );
      expect(filter.windows, isEmpty);
      expect(_lcdValue(tester, FilterSheet.timeLcdKey), '22:00 - 03:00');
      expect(picker.initials, const [
        TimeOfDay(hour: 0, minute: 0),
        TimeOfDay(hour: 0, minute: 0),
      ]);
      for (final key in [FilterSheet.timeFromKey, FilterSheet.timeToKey]) {
        expect(tester.widget<AeroHardwareKey>(find.byKey(key)).active, isTrue);
      }
    });

    testWidgets('editing one end keeps the other; cancel changes nothing', (
      tester,
    ) async {
      final picker = _FakeTimePicker([
        null,
        const TimeOfDay(hour: 6, minute: 45),
      ]);
      final container = await _pump(
        tester,
        overrides: [filterTimePickerProvider.overrideWithValue(picker.call)],
      );
      container
          .read(mapFilterProvider.notifier)
          .setTimeRange(TimeOfDayRange(startMinutes: 1320, endMinutes: 180));
      await tester.pump();
      expect(_isOn(tester, FilterSheet.customTimeKey), isTrue);

      await _tap(tester, FilterSheet.timeFromKey);
      expect(
        container.read(mapFilterProvider).timeRange,
        TimeOfDayRange(startMinutes: 1320, endMinutes: 180),
      );
      await _tap(tester, FilterSheet.timeToKey);
      expect(
        container.read(mapFilterProvider).timeRange,
        TimeOfDayRange(startMinutes: 1320, endMinutes: 6 * 60 + 45),
      );
      expect(picker.initials, const [
        TimeOfDay(hour: 22, minute: 0),
        TimeOfDay(hour: 3, minute: 0),
      ]);
      expect(_lcdValue(tester, FilterSheet.timeLcdKey), '22:00 - 06:45');
    });

    testWidgets('tapping a chip clears the custom range', (tester) async {
      final container = await _pump(tester);
      container
          .read(mapFilterProvider.notifier)
          .setTimeRange(TimeOfDayRange(startMinutes: 60, endMinutes: 120));
      await tester.pump();

      await _tap(tester, const Key('filter-window-morning'));
      final filter = container.read(mapFilterProvider);
      expect(filter.timeRange, isNull);
      expect(filter.windows, {TimeWindow.morning});
      expect(_isOn(tester, FilterSheet.customTimeKey), isFalse);
      _expectTimeControls(tester, enabled: false);
    });

    testWidgets('a chip also cancels a half-picked custom range', (
      tester,
    ) async {
      final picker = _FakeTimePicker([const TimeOfDay(hour: 8, minute: 0)]);
      final container = await _pump(
        tester,
        overrides: [filterTimePickerProvider.overrideWithValue(picker.call)],
      );
      await _tap(tester, FilterSheet.customTimeKey);
      await _tap(tester, FilterSheet.timeFromKey);
      await _tap(tester, const Key('filter-window-evening'));
      expect(container.read(mapFilterProvider).windows, {TimeWindow.evening});
      expect(_isOn(tester, FilterSheet.customTimeKey), isFalse);
      _expectTimeControls(tester, enabled: false);
    });

    testWidgets('switching Custom range off clears the range', (tester) async {
      final container = await _pump(tester);
      container
          .read(mapFilterProvider.notifier)
          .setTimeRange(TimeOfDayRange(startMinutes: 60, endMinutes: 120));
      await tester.pump();

      await _tap(tester, FilterSheet.customTimeKey);
      expect(container.read(mapFilterProvider).timeRange, isNull);
      expect(_isOn(tester, FilterSheet.customTimeKey), isFalse);
      _expectTimeControls(tester, enabled: false);
    });

    testWidgets('default picker is the themed 24 h Material picker', (
      tester,
    ) async {
      await _pump(tester);
      await _tap(tester, FilterSheet.customTimeKey);
      await _tap(tester, FilterSheet.timeFromKey);
      await tester.pumpAndSettle();
      final dialog = find.byType(TimePickerDialog);
      expect(dialog, findsOneWidget);
      expect(
        find.ancestor(of: dialog, matching: find.byType(FilterPickerTheme)),
        findsOneWidget,
      );
      final context = tester.element(dialog);
      expect(MediaQuery.of(context).alwaysUse24HourFormat, isTrue);
      final theme = Theme.of(context);
      expect(theme.colorScheme.primary, AsfColors.crimsonPulse);
      expect(theme.timePickerTheme.dialHandColor, AsfColors.crimsonPulse);
      Navigator.of(context).pop();
      await tester.pumpAndSettle();
      expect(dialog, findsNothing);
    });
  });

  group('date', () {
    testWidgets('All time is the default', (tester) async {
      await _pump(tester);
      expect(
        _isOn(tester, FilterSheet.datePresetKey(FilterDatePreset.allTime)),
        isTrue,
      );
      expect(_lcdValue(tester, FilterSheet.dateLcdKey), 'ALL TIME');
    });

    testWidgets('presets set the range relative to the clock', (tester) async {
      final container = await _pump(tester);
      final cases = {
        FilterDatePreset.last7Days: (
          DateTime(2026, 12, 3),
          DateTime(2026, 12, 9),
          '03 Dec 2026 - 09 Dec 2026',
        ),
        FilterDatePreset.thisMonth: (
          DateTime(2026, 12, 1),
          DateTime(2026, 12, 31),
          '01 Dec 2026 - 31 Dec 2026',
        ),
        FilterDatePreset.thisYear: (
          DateTime(2026, 1, 1),
          DateTime(2026, 12, 31),
          '01 Jan 2026 - 31 Dec 2026',
        ),
      };
      for (final MapEntry(key: preset, value: (from, to, label))
          in cases.entries) {
        await _tap(tester, FilterSheet.datePresetKey(preset));
        final filter = container.read(mapFilterProvider);
        expect(filter.fromDate, from, reason: preset.name);
        expect(filter.toDate, to, reason: preset.name);
        expect(_lcdValue(tester, FilterSheet.dateLcdKey), label);
        for (final other in FilterDatePreset.values) {
          expect(
            _isOn(tester, FilterSheet.datePresetKey(other)),
            other == preset,
            reason: '${preset.name} selected, ${other.name} lit?',
          );
        }
      }

      await _tap(tester, FilterSheet.datePresetKey(FilterDatePreset.allTime));
      final filter = container.read(mapFilterProvider);
      expect(filter.fromDate, isNull);
      expect(filter.toDate, isNull);
      expect(_lcdValue(tester, FilterSheet.dateLcdKey), 'ALL TIME');
    });

    testWidgets('a preset near a month start reaches into the last month', (
      tester,
    ) async {
      final container = await _pump(tester, now: DateTime(2026, 3, 2, 1));
      await _tap(tester, FilterSheet.datePresetKey(FilterDatePreset.last7Days));
      final filter = container.read(mapFilterProvider);
      expect(filter.fromDate, DateTime(2026, 2, 24));
      expect(filter.toDate, DateTime(2026, 3, 2));
    });

    testWidgets('Custom opens the range picker; cancel keeps the range', (
      tester,
    ) async {
      final picker = _FakeDateRangePicker([
        DateTimeRange(start: DateTime(2026, 3, 2), end: DateTime(2026, 3, 15)),
        null,
      ]);
      final container = await _pump(
        tester,
        overrides: [
          filterDateRangePickerProvider.overrideWithValue(picker.call),
        ],
      );
      final custom = FilterSheet.datePresetKey(FilterDatePreset.custom);
      await _tap(tester, custom);
      var filter = container.read(mapFilterProvider);
      expect(filter.fromDate, DateTime(2026, 3, 2));
      expect(filter.toDate, DateTime(2026, 3, 15));
      expect(_isOn(tester, custom), isTrue);
      expect(
        _isOn(tester, FilterSheet.datePresetKey(FilterDatePreset.allTime)),
        isFalse,
      );
      expect(
        _lcdValue(tester, FilterSheet.dateLcdKey),
        '02 Mar 2026 - 15 Mar 2026',
      );
      expect(picker.initials.single, isNull);
      expect(picker.currentDate, _now);
      expect(picker.lastDate!.isAfter(_now), isTrue);

      await _tap(tester, custom);
      filter = container.read(mapFilterProvider);
      expect(filter.fromDate, DateTime(2026, 3, 2));
      expect(filter.toDate, DateTime(2026, 3, 15));
      expect(
        picker.initials.last,
        DateTimeRange(start: DateTime(2026, 3, 2), end: DateTime(2026, 3, 15)),
      );
    });

    testWidgets('default range picker uses the picker theme', (tester) async {
      await _pump(tester);
      await _tap(tester, FilterSheet.datePresetKey(FilterDatePreset.custom));
      await tester.pumpAndSettle();
      final dialog = find.byType(DateRangePickerDialog);
      expect(dialog, findsOneWidget);
      expect(
        find.ancestor(of: dialog, matching: find.byType(FilterPickerTheme)),
        findsOneWidget,
      );
      final context = tester.element(dialog);
      expect(
        Theme.of(context).datePickerTheme.rangePickerBackgroundColor,
        AsfColors.obsidianVoid,
      );
      Navigator.of(context).pop();
      await tester.pumpAndSettle();
      expect(dialog, findsNothing);
    });

    testWidgets('months form a grid of three per row and toggle', (
      tester,
    ) async {
      final container = await _pump(tester);
      Rect rect(int month) =>
          tester.getRect(find.byKey(FilterSheet.monthKey(month)));
      expect(find.text('Jan'), findsOneWidget);
      expect(find.text('Dec'), findsOneWidget);
      for (var month = 1; month <= 12; month++) {
        final row = (month - 1) ~/ 3;
        final col = (month - 1) % 3;
        expect(rect(month).top, closeTo(rect(row * 3 + 1).top, 0.01));
        expect(rect(month).left, closeTo(rect(col + 1).left, 0.01));
        if (row > 0) {
          expect(rect(month).top, greaterThan(rect(month - 3).bottom));
        }
      }

      await _tap(tester, FilterSheet.monthKey(1));
      await _tap(tester, FilterSheet.monthKey(12));
      expect(container.read(mapFilterProvider).months, {1, 12});
      expect(_isOn(tester, FilterSheet.monthKey(12)), isTrue);
      await _tap(tester, FilterSheet.monthKey(1));
      expect(container.read(mapFilterProvider).months, {12});
      expect(_isOn(tester, FilterSheet.monthKey(1)), isFalse);
    });

    testWidgets('DAYS switch sets the kind of day', (tester) async {
      final container = await _pump(tester);
      AeroSegmentedSwitch<DayKind?> days() =>
          tester.widget(find.byKey(FilterSheet.dayKindSwitchKey));
      expect(days().value, isNull);
      expect(days().segments.map((s) => s.$2), ['ALL', 'WEEKDAYS', 'WEEKENDS']);

      await _tap(tester, AeroSegmentedSwitch.segmentKey(DayKind.weekends));
      expect(container.read(mapFilterProvider).dayKind, DayKind.weekends);
      await _tap(tester, AeroSegmentedSwitch.segmentKey(DayKind.weekdays));
      expect(container.read(mapFilterProvider).dayKind, DayKind.weekdays);
      expect(days().value, DayKind.weekdays);
      await _tap(tester, AeroSegmentedSwitch.segmentKey(null));
      expect(container.read(mapFilterProvider).dayKind, isNull);
    });
  });

  testWidgets('Reset clears time, date, months and days, not the layers', (
    tester,
  ) async {
    final picker = _FakeTimePicker([const TimeOfDay(hour: 9, minute: 0)]);
    final container = await _pump(
      tester,
      overrides: [filterTimePickerProvider.overrideWithValue(picker.call)],
    );
    await _tap(tester, AeroSegmentedSwitch.segmentKey(MapLayerMode.off));
    await _tap(tester, FilterSheet.customTimeKey);
    await _tap(tester, FilterSheet.timeFromKey);
    await _tap(tester, FilterSheet.datePresetKey(FilterDatePreset.thisYear));
    await _tap(tester, FilterSheet.monthKey(6));
    await _tap(tester, AeroSegmentedSwitch.segmentKey(DayKind.weekends));
    container
        .read(mapFilterProvider.notifier)
        .setTimeRange(TimeOfDayRange(startMinutes: 540, endMinutes: 600));
    await tester.pump();
    expect(container.read(mapFilterProvider).isActive, isTrue);

    await _tap(tester, const Key('filter-reset'));
    expect(container.read(mapFilterProvider), MapFilter());
    expect(_layerMode(container), MapLayerMode.off);
    expect(_isOn(tester, FilterSheet.customTimeKey), isFalse);
    _expectTimeControls(tester, enabled: false);
    expect(
      _isOn(tester, FilterSheet.datePresetKey(FilterDatePreset.allTime)),
      isTrue,
    );
    expect(_lcdValue(tester, FilterSheet.dateLcdKey), 'ALL TIME');
    expect(_isOn(tester, FilterSheet.monthKey(6)), isFalse);
    expect(
      tester
          .widget<AeroSegmentedSwitch<DayKind?>>(
            find.byKey(FilterSheet.dayKindSwitchKey),
          )
          .value,
      isNull,
    );
  });
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  _timeDateTests();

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
        lessThanOrEqualTo(tester.getRect(find.text('MAX LOUDNESS')).top),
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

      await _tap(tester, FilterSheet.resetKey);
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

    await _tap(tester, FilterSheet.resetKey);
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
    // 4 part-of-day pills + Custom range, 5 date presets, 12 months, tags.
    expect(
      find.byType(AeroToggle),
      findsNWidgets(4 + 1 + 5 + 12 + SpotTag.presets.length),
    );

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

      // Custom time range (replaces the chips), a date range, every month
      // and a kind of day.
      notifier
        ..setTimeRange(TimeOfDayRange(startMinutes: 1320, endMinutes: 180))
        ..setDateRange(DateTime(2026, 12, 1), DateTime(2026, 12, 31))
        ..setDayKind(DayKind.weekends);
      for (var month = 1; month <= 12; month++) {
        notifier.toggleMonth(month);
      }
      await tester.pump();
      expect(tester.takeException(), isNull);
      expect(find.byKey(FilterSheet.timeFromKey), findsOneWidget);
      for (var month = 1; month <= 12; month++) {
        _expectToggleNotTruncated(tester, FilterSheet.monthKey(month));
      }
      for (final preset in FilterDatePreset.values) {
        _expectToggleNotTruncated(tester, FilterSheet.datePresetKey(preset));
      }
      _expectToggleNotTruncated(tester, FilterSheet.customTimeKey);
      for (final key in _windowKeys) {
        _expectToggleNotTruncated(tester, key);
      }
      for (final row in _tagRows) {
        for (final key in row) {
          _expectToggleNotTruncated(tester, key);
        }
      }
      // Scroll to each section; nothing overflows on the way.
      for (final key in [
        FilterSheet.layerSwitchKey,
        const Key('filter-max-db'),
        FilterSheet.timeLcdKey,
        FilterSheet.dateLcdKey,
        FilterSheet.monthGridKey,
        FilterSheet.dayKindSwitchKey,
        FilterSheet.tagGridKey,
      ]) {
        await tester.ensureVisible(find.byKey(key));
        await tester.pump();
        expect(tester.takeException(), isNull, reason: '$key');
      }
      final dateValue = find.descendant(
        of: find.byKey(FilterSheet.dateLcdKey),
        matching: find.text(_lcdValue(tester, FilterSheet.dateLcdKey)),
      );
      expect(
        tester.renderObject<RenderParagraph>(dateValue).didExceedMaxLines,
        isFalse,
      );
      expect(
        tester.getRect(dateValue).right,
        lessThanOrEqualTo(
          tester.getRect(find.byKey(FilterSheet.dateLcdKey)).right,
        ),
      );

      final reset = find.byKey(const Key('filter-reset'));
      await tester.ensureVisible(reset);
      await tester.pump();
      expect(
        tester.getRect(reset).width,
        closeTo(
          tester.getRect(find.byKey(FilterSheet.layerSwitchKey)).width,
          0.01,
        ),
      );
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

  for (final size in const [Size(320, 640), Size(360, 800), Size(640, 320)]) {
    final name = '${size.width.toInt()}x${size.height.toInt()}';

    testWidgets('modal sheet stays below the status bar at $name with 1.3x '
        'text', (tester) async {
      const statusBar = 24.0;
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      tester.view.padding = const FakeViewPadding(top: statusBar);
      tester.view.viewPadding = const FakeViewPadding(top: statusBar);
      tester.platformDispatcher.textScaleFactorTestValue = 1.3;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearAllTestValues);
      final container = ProviderContainer(
        overrides: [filterClockProvider.overrideWithValue(() => _now)],
      );
      addTearDown(container.dispose);
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            theme: asfTheme(),
            home: Scaffold(
              body: Builder(
                builder: (context) => Center(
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

      // The whole rounded panel, top edge included, sits below the status
      // bar and inside the screen, capped below the full height.
      final panel = tester.getRect(find.byType(GlassPanel));
      expect(panel.top, greaterThanOrEqualTo(statusBar));
      expect(panel.bottom, lessThanOrEqualTo(size.height));
      expect(
        panel.height,
        lessThanOrEqualTo((size.height - statusBar) * 0.88 + 0.01),
      );

      final title = find.text('FILTERS');
      final titleRect = tester.getRect(title);
      expect(titleRect.top, greaterThanOrEqualTo(panel.top));
      expect(titleRect.bottom, lessThanOrEqualTo(panel.bottom));

      // RESET is reached by scrolling inside the sheet; the title and the
      // panel stay where they are.
      container.read(mapFilterProvider.notifier).setMaxDb(60);
      await tester.pump();
      final reset = find.byKey(FilterSheet.resetKey);
      await tester.ensureVisible(reset);
      await tester.pumpAndSettle();
      final resetRect = tester.getRect(reset);
      expect(resetRect.top, greaterThanOrEqualTo(panel.top));
      expect(resetRect.bottom, lessThanOrEqualTo(panel.bottom));
      expect(tester.getRect(find.byType(GlassPanel)), panel);
      expect(tester.getRect(title), titleRect);
      expect(title.hitTestable(), findsOneWidget);

      await tester.tap(reset);
      await tester.pump();
      expect(container.read(mapFilterProvider), MapFilter());
      expect(tester.takeException(), isNull);
    });
  }
}
