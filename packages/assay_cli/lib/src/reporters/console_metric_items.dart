import 'package:assay_cli/src/reporters/console_style.dart';
import 'package:assay_cli/src/result/metric_report.dart';
import 'package:assay_cli/src/result/metric_values.dart';

/// The block of the values of one metric in the console form of the metric
/// report: a heading with the limit and the counts, the paths where the
/// limit is not in effect, and the values, the highest first.
///
/// Every value over its limit is listed, and as many more of the highest
/// as make [shownAtLeast]; a last line counts the values left out, which
/// the JSON form lists. A row has a mark for a value over its limit, the
/// value, its place and its name; a value over its limit that a suppression
/// silences says so, as does one whose violation the violation of another
/// limit rule at the same function takes over, and a value in a file the
/// limit rule's `exclude` covers. A name that does not fit beside its place goes on the
/// line below it.
final class MetricItems {
  /// Creates the block of [metric] in [report], drawn in [style].
  const MetricItems(this.style, this.report, this.metric);

  /// The marks and the colour the text is drawn with.
  final ConsoleStyle style;

  /// The report the values are of.
  final MetricReport report;

  /// The metric whose values the block lists.
  final Metric metric;

  /// How many values are listed at least, where there are as many.
  static const shownAtLeast = 10;

  /// The column in which the chip of the heading stands.
  static const _chipColumn = 41;

  /// The block, or `null` when nothing was measured for the metric.
  String? block() {
    final items = report.worstFirst(metric);
    if (items.isEmpty) return null;
    final over = items.where((item) => item.value.isOverLimit).length;
    final shown = items.take(over > shownAtLeast ? over : shownAtLeast);
    final width = '${items.first.value.value}'.length;
    final left = items.length - shown.length;
    return [
      _heading(items.length, over),
      ..._excluded(),
      for (final item in shown) ..._rowsOf(item, width),
      if (left > 0)
        style.dim(
          '  ${ConsoleStyle.count(left, 'more value')}, listed by '
          '`assay metrics --reporter json`',
        ),
    ].join('\n');
  }

  String _heading(int measured, int over) {
    final limit = report.limitOf(metric).max.max;
    final label = metric.label;
    final chip = style.joined([
      if (limit == null) 'no limit' else 'limit $limit',
      if (limit != null) '$over over',
      metric.unit.counted(measured),
    ]);
    return style.heading(
      '${label[0].toUpperCase()}${label.substring(1)}',
      style.chip(chip),
      column: _chipColumn,
    );
  }

  /// The line on the paths where the limit is not in effect, or none.
  List<String> _excluded() {
    final limit = report.limitOf(metric);
    if (limit.max.max == null || limit.exclude.isEmpty) return const [];
    return style.wrapped(
      'No limit in ${limit.exclude.join(', ')}',
      first: '  ',
      paint: style.dim,
    );
  }

  /// The rows of [item], whose value is set [width] wide.
  List<String> _rowsOf(MeasuredItem item, int width) {
    final value = item.value;
    final mark = value.isOverLimit ? style.yellow(style.noticeMark) : ' ';
    final place = ConsoleStyle.shown(
      item.name == null
          ? item.file
          : '${item.file}:${item.line}:${item.column}',
    );
    final start = '  $mark ${'${value.value}'.padLeft(width)}  ';
    final name = [
      if (item.name case final name?) ConsoleStyle.shown(name),
      if (value.suppressed) style.chip('suppressed'),
      if (value.takenOverBy != null) style.chip('taken over'),
      if (_limitExcludedFor(item)) style.chip('no limit here'),
    ].join('  ');
    final oneLine = '$start$place  $name'.trimRight();
    if (name.isEmpty ||
        ConsoleStyle.columnsOf(oneLine) <= ConsoleStyle.lineWidth) {
      return [oneLine];
    }
    return ['$start$place', '${' ' * ConsoleStyle.columnsOf(start)}$name'];
  }

  bool _limitExcludedFor(MeasuredItem item) => report.files.any(
    (file) => file.path == item.file && file.limitsExcluded.contains(metric),
  );
}
