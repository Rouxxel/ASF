import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mobile/core/theme/asf_theme.dart';
import 'package:mobile/core/theme/widgets/aero_button_grid.dart';
import 'package:mobile/core/theme/widgets/aero_toggle.dart';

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

Key _cell(int i) => Key('cell-$i');

List<Widget> _toggles(List<String> labels) => [
  for (var i = 0; i < labels.length; i++)
    AeroToggle(
      key: _cell(i),
      label: labels[i],
      value: i.isEven,
      onChanged: (_) {},
    ),
];

void main() {
  group('AeroButtonGrid.chunk', () {
    test('splits into rows of columns with the remainder last', () {
      final items = [for (var i = 0; i < 5; i++) SizedBox(key: _cell(i))];
      final rows = AeroButtonGrid.chunk(items);
      expect(rows.map((r) => r.length), [2, 2, 1]);
      expect(AeroButtonGrid.chunk(items, columns: 3).map((r) => r.length), [
        3,
        2,
      ]);
      expect(AeroButtonGrid.chunk(const []), isEmpty);
    });
  });

  group('AeroButtonGrid geometry', () {
    testWidgets('2 columns: equal widths filling the width, odd last row '
        'spans the full width, rows aligned', (tester) async {
      const width = 320.0;
      await tester.pumpWidget(
        _host(
          AeroButtonGrid(
            rows: AeroButtonGrid.chunk(
              _toggles(['ON', 'OFF', 'AM', 'PM', 'ALL']),
            ),
          ),
          width: width,
        ),
      );

      Rect rect(int i) => tester.getRect(find.byKey(_cell(i)));
      final gridRect = tester.getRect(find.byType(AeroButtonGrid));
      expect(gridRect.width, moreOrLessEquals(width));

      const cellWidth = (width - AeroButtonGrid.gap) / 2;
      for (final i in [0, 1, 2, 3]) {
        expect(rect(i).width, moreOrLessEquals(cellWidth), reason: 'cell $i');
      }
      // Columns line up across rows.
      expect(rect(0).left, moreOrLessEquals(rect(2).left));
      expect(rect(1).left, moreOrLessEquals(rect(3).left));
      expect(rect(0).left, moreOrLessEquals(gridRect.left));
      expect(rect(1).right, moreOrLessEquals(gridRect.right));
      expect(
        rect(1).left - rect(0).right,
        moreOrLessEquals(AeroButtonGrid.gap),
      );
      // Cells in a row share top and height.
      expect(rect(0).top, moreOrLessEquals(rect(1).top));
      expect(rect(0).height, moreOrLessEquals(rect(1).height));
      expect(rect(2).top, moreOrLessEquals(rect(3).top));
      // Rows are separated by the shared gap.
      expect(
        rect(2).top - rect(0).bottom,
        moreOrLessEquals(AeroButtonGrid.gap),
      );
      // The odd last cell spans the full width.
      expect(rect(4).left, moreOrLessEquals(gridRect.left));
      expect(rect(4).width, moreOrLessEquals(width));
      expect(tester.takeException(), isNull);
    });

    testWidgets('row height is the tallest cell', (tester) async {
      await tester.pumpWidget(
        _host(
          AeroButtonGrid(
            rows: [
              [
                const SizedBox(key: Key('short'), height: 20),
                const SizedBox(key: Key('tall'), height: 50),
              ],
            ],
          ),
        ),
      );
      expect(tester.getSize(find.byKey(const Key('short'))).height, 50);
      expect(tester.getSize(find.byKey(const Key('tall'))).height, 50);
    });

    testWidgets('no overflow at 300 dp with 1.3x text; scales down evenly '
        'and labels stay on one line', (tester) async {
      const width = 300.0;
      const labels = [
        'Night (22-06)',
        'Morning (06-12)',
        'Afternoon (12-18)',
        'Evening (18-22)',
        'Custom range',
      ];
      await tester.pumpWidget(
        _host(
          AeroButtonGrid(rows: AeroButtonGrid.chunk(_toggles(labels))),
          width: width,
          textScale: 1.3,
        ),
      );
      expect(tester.takeException(), isNull);

      final gridRect = tester.getRect(find.byType(AeroButtonGrid));
      expect(gridRect.width, lessThanOrEqualTo(width + 0.01));
      Rect rect(int i) => tester.getRect(find.byKey(_cell(i)));
      for (final i in [1, 2, 3]) {
        expect(rect(i).width, moreOrLessEquals(rect(0).width));
      }
      expect(rect(0).left, moreOrLessEquals(rect(2).left));
      expect(rect(1).left, moreOrLessEquals(rect(3).left));
      expect(rect(4).right, moreOrLessEquals(rect(1).right));

      for (final label in labels) {
        final paragraph = tester.renderObject<RenderParagraph>(
          find.text(label),
        );
        expect(paragraph.didExceedMaxLines, isFalse, reason: label);
        final painter = TextPainter(
          text: paragraph.text,
          textDirection: TextDirection.ltr,
          textScaler: paragraph.textScaler,
        )..layout();
        expect(
          paragraph.size.width,
          greaterThanOrEqualTo(painter.width - 0.5),
          reason: '$label is clipped',
        );
        expect(paragraph.size.height, lessThan(painter.height * 1.5));
        painter.dispose();
      }
    });
  });
}
