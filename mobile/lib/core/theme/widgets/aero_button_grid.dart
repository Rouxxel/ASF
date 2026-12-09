import 'package:material_ui/material_ui.dart';

/// Grid of pressable buttons in equal-width cells that fill the available
/// width, with [gap] between cells and rows.
///
/// Every row stretches its cells to equal widths and to the height of its
/// tallest cell; a row with fewer cells than the others (such as an odd last
/// item) spans the full width. When a label needs more room than its cell
/// offers, the whole grid scales down uniformly so labels never ellipsize or
/// wrap and all cells keep the same size.
///
/// Build [rows] by hand for mixed layouts, or with [chunk] for a flat list:
///
/// ```dart
/// AeroButtonGrid(rows: AeroButtonGrid.chunk([a, b, c], columns: 2))
/// ```
class AeroButtonGrid extends StatelessWidget {
  const AeroButtonGrid({super.key, required this.rows});

  /// Rows of cells, top to bottom.
  final List<List<Widget>> rows;

  /// Space between cells and between rows.
  static const double gap = 8;

  /// Splits [children] into rows of [columns] cells; the last row keeps the
  /// remainder and therefore spans the full width.
  static List<List<Widget>> chunk(List<Widget> children, {int columns = 2}) => [
    for (var i = 0; i < children.length; i += columns)
      children.sublist(
        i,
        i + columns > children.length ? children.length : i + columns,
      ),
  ];

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) => FittedBox(
        fit: BoxFit.scaleDown,
        child: ConstrainedBox(
          constraints: BoxConstraints(minWidth: constraints.maxWidth),
          // At least as wide as the widest row needs at natural size: a row
          // of n equal cells needs n times its widest cell.
          child: IntrinsicWidth(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (var r = 0; r < rows.length; r++) ...[
                  if (r > 0) const SizedBox(height: gap),
                  IntrinsicHeight(
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        for (var c = 0; c < rows[r].length; c++) ...[
                          if (c > 0) const SizedBox(width: gap),
                          Expanded(child: rows[r][c]),
                        ],
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
