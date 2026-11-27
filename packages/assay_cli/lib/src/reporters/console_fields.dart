import 'package:assay_cli/src/reporters/console_spans.dart';
import 'package:assay_cli/src/reporters/console_style.dart';
import 'package:assay_cli/src/reporters/console_table.dart';

/// The table of [fields], each a label, as secondary text, with its value
/// beside it, as a head box holds the facts of a run: the values stand in
/// one column, which takes the width the labels leave.
ConsoleTable fieldTable(ConsoleStyle style, List<Field> fields) => ConsoleTable(
  const [TableColumn(''), TableColumn('', flexible: true)],
  [
    for (final (:label, :value, :paint) in fields)
      CellRow([Span(label, paint: style.dim), Span(value, paint: paint)]),
  ],
);

/// One field of a [fieldTable]: its label, its value, and what paints the
/// value, or `null` for nothing.
typedef Field = ({String label, String value, Paint? paint});

/// The field [label] with [value], painted with [paint] where it is given.
Field field(String label, String value, {Paint? paint}) =>
    (label: label, value: value, paint: paint);
