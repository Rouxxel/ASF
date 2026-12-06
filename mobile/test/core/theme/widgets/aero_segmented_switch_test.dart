import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mobile/core/theme/asf_theme.dart';
import 'package:mobile/core/theme/tokens.dart';
import 'package:mobile/core/theme/widgets/aero_segmented_switch.dart';

enum _Mode { both, heatmap, dots, off }

const _segments = <(_Mode, String, IconData?)>[
  (_Mode.both, 'BOTH', Icons.layers),
  (_Mode.heatmap, 'HEATMAP', Icons.blur_on),
  (_Mode.dots, 'DOTS', Icons.scatter_plot),
  (_Mode.off, 'OFF', Icons.layers_clear),
];

Widget _host(Widget child, {double width = 320, double textScale = 1.0}) {
  return MaterialApp(
    theme: asfTheme(),
    home: MediaQuery(
      data: MediaQueryData(
        size: Size(width, 640),
        textScaler: TextScaler.linear(textScale),
      ),
      child: Scaffold(
        body: Center(
          child: SizedBox(width: width, child: child),
        ),
      ),
    ),
  );
}

/// Stateful host that applies every reported value.
class _Harness extends StatefulWidget {
  const _Harness({required this.changes, this.columns});

  final List<_Mode> changes;
  final int? columns;

  @override
  State<_Harness> createState() => _HarnessState();
}

class _HarnessState extends State<_Harness> {
  _Mode _value = _Mode.both;

  @override
  Widget build(BuildContext context) => AeroSegmentedSwitch<_Mode>(
    segments: _segments,
    value: _value,
    semanticsLabel: 'Map layers',
    columns: widget.columns,
    onChanged: (v) {
      widget.changes.add(v);
      setState(() => _value = v);
    },
  );
}

Color? _labelColor(WidgetTester tester, String label) =>
    tester.widget<Text>(find.text(label)).style?.color;

/// Asserts [text] is drawn in full inside [segment]: not clipped to fewer
/// glyphs, only ever scaled down by its [FittedBox].
void _expectFitsUnclipped(WidgetTester tester, Finder text, Finder segment) {
  final paragraph = tester.renderObject<RenderParagraph>(text);
  expect(paragraph.didExceedMaxLines, isFalse);
  expect(
    paragraph.size.width,
    greaterThanOrEqualTo(
      paragraph.getMaxIntrinsicWidth(double.infinity) - 0.01,
    ),
  );
  final fitted = find.ancestor(of: text, matching: find.byType(FittedBox));
  expect(fitted, findsOneWidget);
  expect(tester.widget<FittedBox>(fitted).fit, BoxFit.scaleDown);
  final box = tester.renderObject<RenderFittedBox>(fitted);
  final transform = Matrix4.identity();
  box.applyPaintTransform(box.child!, transform);
  expect(transform.getMaxScaleOnAxis(), lessThanOrEqualTo(1 + 1e-6));

  final segmentRect = tester.getRect(segment);
  final textRect = tester.getRect(text);
  expect(textRect.left, greaterThanOrEqualTo(segmentRect.left - 0.01));
  expect(textRect.right, lessThanOrEqualTo(segmentRect.right + 0.01));
  expect(textRect.top, greaterThanOrEqualTo(segmentRect.top - 0.01));
  expect(textRect.bottom, lessThanOrEqualTo(segmentRect.bottom + 0.01));
}

BoxDecoration _segmentDecoration(WidgetTester tester, _Mode mode) {
  final container = tester.widget<AnimatedContainer>(
    find.descendant(
      of: find.byKey(AeroSegmentedSwitch.segmentKey(mode)),
      matching: find.byType(AnimatedContainer),
    ),
  );
  return container.decoration! as BoxDecoration;
}

void main() {
  testWidgets('tapping a segment reports its value and lights it', (
    tester,
  ) async {
    final changes = <_Mode>[];
    await tester.pumpWidget(_host(_Harness(changes: changes)));

    expect(_labelColor(tester, 'BOTH'), AsfColors.textPrimary);
    expect(_labelColor(tester, 'DOTS'), AsfColors.textMuted);
    expect(_segmentDecoration(tester, _Mode.both).boxShadow, isNotEmpty);
    expect(_segmentDecoration(tester, _Mode.dots).boxShadow, isEmpty);

    await tester.tap(find.byKey(AeroSegmentedSwitch.segmentKey(_Mode.dots)));
    await tester.pumpAndSettle();

    expect(changes, [_Mode.dots]);
    expect(_labelColor(tester, 'DOTS'), AsfColors.textPrimary);
    expect(_labelColor(tester, 'BOTH'), AsfColors.textMuted);
    expect(_segmentDecoration(tester, _Mode.dots).boxShadow, isNotEmpty);
    expect(_segmentDecoration(tester, _Mode.both).boxShadow, isEmpty);
    expect(
      _segmentDecoration(tester, _Mode.dots).gradient,
      isNot(AsfGradients.recessedChrome),
    );
    expect(
      _segmentDecoration(tester, _Mode.both).gradient,
      AsfGradients.recessedChrome,
    );
  });

  testWidgets('tapping the active segment does not report a change', (
    tester,
  ) async {
    final changes = <_Mode>[];
    await tester.pumpWidget(_host(_Harness(changes: changes)));
    await tester.tap(find.byKey(AeroSegmentedSwitch.segmentKey(_Mode.both)));
    await tester.pumpAndSettle();
    expect(changes, isEmpty);
  });

  testWidgets('four segments fit at 300 dp with 1.3x text', (tester) async {
    tester.view.physicalSize = const Size(300, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      _host(_Harness(changes: []), width: 300, textScale: 1.3),
    );
    expect(tester.takeException(), isNull);

    final switchRect = tester.getRect(find.byType(AeroSegmentedSwitch<_Mode>));
    expect(switchRect.width, lessThanOrEqualTo(300));

    final widths = <double>[];
    for (final (mode, label, _) in _segments) {
      final segment = find.byKey(AeroSegmentedSwitch.segmentKey(mode));
      final rect = tester.getRect(segment);
      widths.add(rect.width);
      expect(rect.left, greaterThanOrEqualTo(switchRect.left));
      expect(rect.right, lessThanOrEqualTo(switchRect.right));

      final text = tester.widget<Text>(find.text(label));
      expect(text.maxLines, 1);
      expect(text.softWrap, isFalse);
      expect(text.overflow, isNot(TextOverflow.ellipsis));
      _expectFitsUnclipped(tester, find.text(label), segment);

      // One line: no wrapping.
      final paragraph = tester.renderObject<RenderParagraph>(find.text(label));
      final lineHeight = paragraph.getFullHeightForCaret(
        const TextPosition(offset: 0),
      );
      expect(paragraph.size.height, lessThan(lineHeight * 1.5), reason: label);
    }
    for (final w in widths) {
      expect(w, closeTo(widths.first, 0.01));
    }
    // Narrow segments hide their icons to give the label the room.
    expect(find.byIcon(Icons.layers), findsNothing);
  });

  testWidgets('defaults to one row', (tester) async {
    await tester.pumpWidget(_host(_Harness(changes: [])));
    final tops = [
      for (final (mode, _, _) in _segments)
        tester.getRect(find.byKey(AeroSegmentedSwitch.segmentKey(mode))).top,
    ];
    for (final top in tops) {
      expect(top, closeTo(tops.first, 0.01));
    }
  });

  for (final (width, textScale) in const [(300.0, 1.3), (600.0, 1.0)]) {
    testWidgets('columns: 2 forms a 2x2 grid at $width dp, ${textScale}x', (
      tester,
    ) async {
      tester.view.physicalSize = Size(width, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        _host(
          _Harness(changes: [], columns: 2),
          width: width,
          textScale: textScale,
        ),
      );
      expect(tester.takeException(), isNull);

      Rect rect(_Mode mode) =>
          tester.getRect(find.byKey(AeroSegmentedSwitch.segmentKey(mode)));
      final both = rect(_Mode.both);
      final heatmap = rect(_Mode.heatmap);
      final dots = rect(_Mode.dots);
      final off = rect(_Mode.off);
      expect(heatmap.top, closeTo(both.top, 0.01));
      expect(off.top, closeTo(dots.top, 0.01));
      expect(dots.left, closeTo(both.left, 0.01));
      expect(off.left, closeTo(heatmap.left, 0.01));
      for (final r in [heatmap, dots, off]) {
        expect(r.size.width, closeTo(both.size.width, 0.01));
        expect(r.size.height, closeTo(both.size.height, 0.01));
      }
      // Same gap between columns and between rows.
      final columnGap = heatmap.left - both.right;
      final rowGap = dots.top - both.bottom;
      expect(columnGap, greaterThan(0));
      expect(rowGap, closeTo(columnGap, 0.01));

      final switchRect = tester.getRect(
        find.byType(AeroSegmentedSwitch<_Mode>),
      );
      expect(switchRect.width, lessThanOrEqualTo(width));
      for (final (mode, label, _) in _segments) {
        final segment = find.byKey(AeroSegmentedSwitch.segmentKey(mode));
        expect(rect(mode).right, lessThanOrEqualTo(switchRect.right));
        expect(rect(mode).bottom, lessThanOrEqualTo(switchRect.bottom));
        _expectFitsUnclipped(tester, find.text(label), segment);
      }
      // Wider grid cells have room for the icons again.
      expect(find.byIcon(Icons.layers), findsOneWidget);
    });
  }

  testWidgets('columns: 2 keeps tapping and lighting segments', (tester) async {
    final changes = <_Mode>[];
    await tester.pumpWidget(_host(_Harness(changes: changes, columns: 2)));
    await tester.tap(find.byKey(AeroSegmentedSwitch.segmentKey(_Mode.off)));
    await tester.pumpAndSettle();
    expect(changes, [_Mode.off]);
    expect(_labelColor(tester, 'OFF'), AsfColors.textPrimary);
    expect(_labelColor(tester, 'BOTH'), AsfColors.textMuted);
  });

  testWidgets('a short last row keeps equal cell widths', (tester) async {
    await tester.pumpWidget(
      _host(
        AeroSegmentedSwitch<_Mode>(
          segments: _segments.sublist(0, 3),
          value: _Mode.both,
          columns: 2,
          onChanged: (_) {},
        ),
      ),
    );
    final both = tester.getRect(
      find.byKey(AeroSegmentedSwitch.segmentKey(_Mode.both)),
    );
    final dots = tester.getRect(
      find.byKey(AeroSegmentedSwitch.segmentKey(_Mode.dots)),
    );
    expect(dots.width, closeTo(both.width, 0.01));
    expect(dots.left, closeTo(both.left, 0.01));
    expect(dots.top, greaterThan(both.bottom));
  });

  testWidgets('wide segments show their icons', (tester) async {
    await tester.pumpWidget(_host(_Harness(changes: []), width: 600));
    expect(find.byIcon(Icons.layers), findsOneWidget);
    expect(find.byIcon(Icons.scatter_plot), findsOneWidget);
  });

  testWidgets('exposes a radio group with one checked segment', (tester) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(_host(_Harness(changes: [])));

    expect(
      tester.getSemantics(
        find.byKey(AeroSegmentedSwitch.segmentKey(_Mode.both)),
      ),
      isSemantics(
        label: 'BOTH',
        isInMutuallyExclusiveGroup: true,
        hasCheckedState: true,
        isChecked: true,
        hasTapAction: true,
      ),
    );
    expect(
      tester.getSemantics(
        find.byKey(AeroSegmentedSwitch.segmentKey(_Mode.off)),
      ),
      isSemantics(
        label: 'OFF',
        isInMutuallyExclusiveGroup: true,
        hasCheckedState: true,
        isChecked: false,
        hasTapAction: true,
      ),
    );
    final group = tester.getSemantics(find.byType(AeroSegmentedSwitch<_Mode>));
    expect(group.getSemanticsData().role, SemanticsRole.radioGroup);
    expect(group.label, 'Map layers');
    handle.dispose();
  });
}
