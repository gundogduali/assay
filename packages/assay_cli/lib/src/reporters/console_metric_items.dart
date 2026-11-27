import 'package:assay_cli/src/reporters/console_box.dart';
import 'package:assay_cli/src/reporters/console_spans.dart';
import 'package:assay_cli/src/reporters/console_style.dart';
import 'package:assay_cli/src/reporters/console_table.dart';
import 'package:assay_cli/src/result/metric_report.dart';
import 'package:assay_cli/src/result/metric_values.dart';

/// The box of the values of one metric in the console form of the metric
/// report: titled with the metric, with the limit and the counts on the
/// right, the paths where the limit is not in effect, and a table of the
/// values, the highest first.
///
/// Every value over its limit is listed, and as many more of the highest
/// as make [shownAtLeast]; a last row counts the values left out, which
/// the JSON form lists. A row has a mark for a value over its limit, the
/// value, its file, its line and its name; a value over its limit that a
/// suppression silences says so, as does one whose violation the violation
/// of another limit rule at the same function takes over, and a value in a
/// file the limit rule's `exclude` covers. A metric of whole files, such
/// as the file length, has no line and no name, and no columns for them.
final class MetricItems {
  /// Creates the box of [metric] in [report], drawn in [style].
  const MetricItems(this.style, this.report, this.metric);

  /// The marks and the colour the text is drawn with.
  final ConsoleStyle style;

  /// The report the values are of.
  final MetricReport report;

  /// The metric whose values the box lists.
  final Metric metric;

  /// How many values are listed at least, where there are as many.
  static const shownAtLeast = 10;

  /// The box, or `null` when nothing was measured for the metric.
  ConsoleBox? box() {
    final items = report.worstFirst(metric);
    if (items.isEmpty) return null;
    final over = items.where((item) => item.value.isOverLimit).length;
    final shown = items.take(over > shownAtLeast ? over : shownAtLeast);
    final left = items.length - shown.length;
    final named = items.any((item) => item.name != null);
    final label = metric.label;
    return ConsoleBox(
      '${label[0].toUpperCase()}${label.substring(1)}',
      [
        if (_excluded() case final excluded?) ...[excluded, const BoxGap()],
        ConsoleTable(_columns(named: named), [
          for (final item in shown) _rowOf(item, named: named),
          if (left > 0)
            TextRow([
              Span(
                '${ConsoleStyle.count(left, 'more value')}, listed by '
                '`assay metrics --reporter json`',
                paint: style.dim,
              ),
            ]),
        ]),
      ],
      right: _counts(items.length, over),
    );
  }

  /// The text on the right of the top line: the limit, how many values are
  /// over it of the [measured], and how many were measured.
  String _counts(int measured, int over) {
    final limit = report.limitOf(metric).max.max;
    return style.joined([
      if (limit == null) 'no limit' else 'limit $limit',
      if (limit != null) '$over over',
      metric.unit.counted(measured),
    ]);
  }

  /// The row on the paths where the limit is not in effect, or `null`.
  BoxText? _excluded() {
    final limit = report.limitOf(metric);
    if (limit.max.max == null || limit.exclude.isEmpty) return null;
    return BoxText.of(
      'No limit in ${limit.exclude.join(', ')}',
      paint: style.dim,
    );
  }

  /// The columns of the table: the mark, the value, the file, where the
  /// values are [named] the line and the name, and what is said of the
  /// value.
  static List<TableColumn> _columns({required bool named}) => [
    const TableColumn(''),
    const TableColumn.right('Value'),
    const TableColumn('File'),
    if (named) ...const [TableColumn('Line'), TableColumn('Name')],
    const TableColumn(''),
  ];

  /// The row of [item], among values that are [named] or not.
  CellRow _rowOf(MeasuredItem item, {required bool named}) {
    final value = item.value;
    final paint = value.isOverLimit ? style.yellow : null;
    final marks = [
      if (value.suppressed) 'suppressed',
      if (value.takenOverBy != null) 'taken over',
      if (_limitExcludedFor(item)) 'no limit here',
    ];
    return CellRow([
      Span(value.isOverLimit ? style.noticeMark : '', paint: paint),
      Span('${value.value}', paint: paint),
      Span(item.file),
      if (named) ...[
        Span(item.name == null ? style.noLine : '${item.line}:${item.column}'),
        Span(item.name ?? ''),
      ],
      Span(style.joined(marks), paint: style.dim),
    ]);
  }

  bool _limitExcludedFor(MeasuredItem item) => report.files.any(
    (file) => file.path == item.file && file.limitsExcluded.contains(metric),
  );
}
