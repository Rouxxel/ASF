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
  const _Harness({required this.changes});

  final List<_Mode> changes;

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
    onChanged: (v) {
      widget.changes.add(v);
      setState(() => _value = v);
    },
  );
}

Color? _labelColor(WidgetTester tester, String label) =>
    tester.widget<Text>(find.text(label)).style?.color;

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
      expect(text.overflow, TextOverflow.ellipsis);

      // One line: no wrapping even when the label ellipsizes.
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
