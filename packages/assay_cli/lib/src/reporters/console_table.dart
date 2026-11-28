import 'dart:math';

import 'package:assay_cli/src/reporters/console_box.dart';
import 'package:assay_cli/src/reporters/console_spans.dart';
import 'package:assay_cli/src/reporters/console_style.dart';

/// One column of a [ConsoleTable].
final class TableColumn {
  /// Creates the column headed [name], its cells set on the left. A
  /// [flexible] column takes the width the others leave, and its cells
  /// break inside it; a table has one at most.
  const TableColumn(this.name, {this.flexible = false}) : toTheRight = false;

  /// Creates the column headed [name] whose cells stand on the right, as a
  /// number and a range of lines do.
  const TableColumn.right(this.name) : toTheRight = true, flexible = false;

  /// The name in the header row, which may be empty: a column of marks has
  /// none.
  final String name;

  /// Whether the cells stand on the right of the column.
  final bool toTheRight;

  /// Whether the column takes the width the others leave.
  final bool flexible;
}

/// One row of a [ConsoleTable].
sealed class TableRow {
  const TableRow();
}

/// A row of cells, one for each column, in the order of the columns.
final class CellRow extends TableRow {
  /// Creates the row of [cells]. A row with fewer cells than the table has
  /// columns has empty ones at its end.
  const CellRow(this.cells);

  /// The cells, each one piece of text.
  final List<Span> cells;
}

/// A row of text that runs from the left of a column to the right of the
/// box: a sub-heading, such as a path over its rows, or a text under a
/// row, such as a message.
final class TextRow extends TableRow {
  /// Creates the row of [spans] that starts [indent] columns after the
  /// start of the column at [under], and whose later lines start [hanging]
  /// columns further in. A negative [indent] starts the row before its
  /// column, as a sub-heading over the rows of a table drawn some columns
  /// in stands out of it, and never before the left of the box.
  const TextRow(
    this.spans, {
    this.under = 0,
    this.indent = 0,
    this.hanging = 0,
  });

  /// The pieces of the text.
  final List<Span> spans;

  /// The index of the column the text starts at.
  final int under;

  /// The columns between the start of that column and the text.
  final int indent;

  /// The columns before every line after the first, beyond the start.
  final int hanging;
}

/// An empty row, which stands between two groups of rows.
final class GapRow extends TableRow {
  /// Creates the row.
  const GapRow();
}

/// A table inside a box: a header row of the names of its columns, a rule
/// below it, then its rows.
///
/// A column is as wide as its widest cell and its name. Where the columns
/// do not fit, the flexible one is made narrower first, then the widest of
/// the others, and a cell breaks inside its column, a path after a slash.
/// A column with no name and no text in any cell takes no width at all.
/// Columns stand two spaces apart. The header row and its rule are left
/// out where no column has a name.
final class ConsoleTable implements BoxPart {
  /// Creates the table of [columns] and [rows], [indent] columns in from
  /// the left of the box.
  const ConsoleTable(this.columns, this.rows, {this.indent = 0});

  /// The columns, from the left.
  final List<TableColumn> columns;

  /// The rows, from the top.
  final List<TableRow> rows;

  /// The columns before the table.
  final int indent;

  static const _gap = 2;

  /// The narrowest a flexible column is made before the others are.
  static const _narrowestFlexible = 12;

  /// Where a text breaks into the pieces of a path: at a space, and after
  /// a slash.
  static final _afterSpaceOrSlash = RegExp(' |(?<=/)');

  @override
  List<String> linesIn(ConsoleStyle style, int width) {
    final widths = _widthsIn(width - indent);
    final layout = _Layout(this, widths, style);
    return [
      if (columns.any((column) => column.name.isNotEmpty)) ...[
        // A name breaks inside its column, as any cell does, where the
        // columns are narrower than their names.
        ...layout.cells([
          for (final column in columns) Span(column.name, paint: style.dim),
        ]),
        layout.rule(),
      ],
      for (final row in rows)
        ...switch (row) {
          CellRow(:final cells) => layout.cells(cells),
          TextRow() => layout.text(row, width),
          GapRow() => const [''],
        },
    ];
  }

  /// The columns the table takes where none of its cells is broken: each
  /// column as wide as its widest text and its name, two spaces between
  /// two, and the indent before them. A table drawn wider than that is not
  /// narrowed.
  int get naturalWidth {
    final widths = <int>[
      for (final (index, column) in columns.indexed)
        if (_naturalWidth(index, column) case final width when width > 0) width,
    ];
    final cells = widths.fold(0, (sum, width) => sum + width);
    return indent + cells + _gap * max<int>(0, widths.length - 1);
  }

  /// The text of the cell of [row] at [column], empty where it has none.
  static String _textAt(CellRow row, int column) =>
      column < row.cells.length ? row.cells[column].text : '';

  /// The width of each column where the table may take [available]
  /// columns.
  List<int> _widthsIn(int available) {
    final widths = [
      for (final (index, column) in columns.indexed)
        _naturalWidth(index, column),
    ];
    final shown = [
      for (final (index, width) in widths.indexed)
        if (width > 0) index,
    ];
    final gaps = _gap * max<int>(0, shown.length - 1);
    // A flexible column that takes no width is left out like any other.
    final flexible = columns.indexWhere((column) => column.flexible);
    if (flexible >= 0 && widths[flexible] == 0) {
      return _narrowedTo(widths, available, gaps, flexible: -1);
    }
    return _narrowedTo(widths, available, gaps, flexible: flexible);
  }

  /// [widths] made narrower until they and [gaps] fit in [available]
  /// columns, and the column at [flexible], where there is one, made as
  /// wide as the width left.
  ///
  /// The widest column is made narrower first, but at first no column
  /// narrower than the widest word of its text, so that text breaks between
  /// its words; where that is not enough, no path narrower than the widest
  /// of its directories and its file name, where that makes the table fit,
  /// so that a path breaks after a slash and no word breaks inside; and
  /// only where that does not fit either is a word broken.
  List<int> _narrowedTo(
    List<int> widths,
    int available,
    int gaps, {
    required int flexible,
  }) {
    if (flexible >= 0) {
      widths[flexible] = min(widths[flexible], _narrowestFlexible);
    }
    int total(List<int> widths) => widths.fold(gaps, (sum, w) => sum + w);
    void narrow(List<int> widths, Pattern breaks) {
      final floors = [
        for (final (index, column) in columns.indexed)
          _widestPiece(index, column, breaks),
      ];
      while (total(widths) > available) {
        final narrowed = _widestOf(widths, floors, but: flexible);
        if (narrowed == null) break;
        widths[narrowed]--;
      }
    }

    narrow(widths, ' ');
    final pathsBroken = [...widths];
    narrow(pathsBroken, _afterSpaceOrSlash);
    if (total(pathsBroken) <= available) {
      widths.setAll(0, pathsBroken);
    } else {
      narrow(widths, '');
    }
    if (flexible >= 0 && total(widths) < available) {
      widths[flexible] += available - total(widths);
    }
    return widths;
  }

  /// The width of the column at [index], [column], as its widest text
  /// makes it.
  int _naturalWidth(int index, TableColumn column) => [
    ConsoleStyle.columnsOf(column.name),
    for (final row in rows)
      if (row is CellRow)
        ConsoleStyle.columnsOf(ConsoleStyle.shown(_textAt(row, index))),
  ].reduce(max);

  /// The width of the widest piece of the text of the column at [index],
  /// [column], with its name, the text broken at [breaks]: a piece that a
  /// line breaks inside only once no column can be made narrower down to
  /// its widest piece. Broken at spaces, a path is one piece; broken after
  /// a slash too, its pieces are its directories and its file name, so that
  /// a path breaks after a slash before any word breaks inside.
  int _widestPiece(int index, TableColumn column, Pattern breaks) =>
      [
            column.name,
            for (final row in rows)
              if (row is CellRow) ConsoleStyle.shown(_textAt(row, index)),
          ]
          .expand((text) => text.split(breaks))
          .fold(1, (widest, word) => max(widest, ConsoleStyle.columnsOf(word)));

  /// The index of the widest of [widths] but the one at [but] that is
  /// wider than its floor among [floors], or `null` where none is.
  static int? _widestOf(
    List<int> widths,
    List<int> floors, {
    required int but,
  }) {
    int? widest;
    for (final (index, width) in widths.indexed) {
      if (index == but || width <= floors[index]) continue;
      if (widest == null || width > widths[widest]) widest = index;
    }
    return widest;
  }
}

/// How the rows of one table are set in the widths of its columns.
final class _Layout {
  _Layout(this.table, this.widths, this.style);

  final ConsoleTable table;
  final List<int> widths;
  final ConsoleStyle style;

  /// The column at which the column at [index] starts.
  int startOf(int index) {
    var start = table.indent;
    for (var column = 0; column < index && column < widths.length; column++) {
      if (widths[column] > 0) start += widths[column] + ConsoleTable._gap;
    }
    return start;
  }

  /// The column after the last of the table.
  int get end => startOf(widths.length) - ConsoleTable._gap;

  /// The lines of a row of [cells], each cell set in its column.
  List<String> cells(List<Span> cells) {
    final set = [
      for (final (index, width) in widths.indexed)
        if (index < cells.length && width > 0)
          setIn([cells[index]], width)
        else
          const [''],
    ];
    final height = set.fold(0, (tallest, lines) => max(tallest, lines.length));
    return [
      for (var line = 0; line < height; line++)
        _joined([
          for (final (index, width) in widths.indexed)
            if (width > 0)
              padded(
                line < set[index].length ? set[index][line] : '',
                width,
                toTheRight: table.columns[index].toTheRight,
              ),
        ]),
    ];
  }

  String _joined(List<String> cells) =>
      '${' ' * table.indent}${cells.join(' ' * ConsoleTable._gap)}'.trimRight();

  /// The rule below the header row: from the first column that has a name
  /// to the end of the table.
  String rule() {
    final first = table.columns.indexWhere((column) => column.name.isNotEmpty);
    final start = startOf(first);
    return '${' ' * start}'
        '${style.dim((style.unicode ? '─' : '-') * max(1, end - start))}';
  }

  /// The lines of [row], from the start of its column to [width].
  List<String> text(TextRow row, int width) {
    final start = max(0, startOf(row.under) + row.indent);
    return [
      for (final line in setIn(row.spans, width - start, hanging: row.hanging))
        '${' ' * start}$line'.trimRight(),
    ];
  }
}
