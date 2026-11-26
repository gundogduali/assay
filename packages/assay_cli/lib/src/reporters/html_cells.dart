import 'package:assay_cli/src/reporters/html_text.dart';
import 'package:assay_cli/src/result/metric_values.dart';

/// The mark of a value over its limit, an upward triangle.
const overMark = '<span class="mark" aria-hidden="true">&#9650;</span>';

/// The mark of a value over its limit that a suppression silences, or that
/// the violation of another limit rule takes over, the same triangle drawn
/// hollow.
const quietMark = '<span class="mark" aria-hidden="true">&#9651;</span>';

/// The cell of [value] in a table of the HTML metric report.
///
/// A value over its limit carries the mark of one and its limit beside it,
/// as `72 / 60`, so that it is told by text and not by its colour alone;
/// one that a suppression silences says so as well, and so does one whose
/// violation the violation of another limit rule takes over. A value in a
/// file that the limit rule's `exclude` covers, [limitExcluded], says that
/// it has no limit there.
String valueCell(MeasuredValue value, {required bool limitExcluded}) {
  final number = grouped(value.value);
  final limit = value.limit.max;
  if (limit != null && value.isOverLimit) {
    final of = '<span class="limit"> / ${grouped(limit)}</span>';
    if (value.takenOverBy case final rule?) {
      return '<td class="n quiet" title="over its limit of $limit; the '
          'violation of ${escaped(rule)} at the function takes it over">'
          '$quietMark$number$of<span class="tag">taken over</span></td>';
    }
    if (value.suppressed) {
      return '<td class="n quiet" title="over its limit of $limit; a '
          'suppression silences it">$quietMark$number$of'
          '<span class="tag">suppressed</span></td>';
    }
    return '<td class="n over" title="over its limit of $limit">'
        '$overMark$number$of</td>';
  }
  if (limitExcluded) {
    return '<td class="n">$number<span class="tag">no limit here</span></td>';
  }
  return '<td class="n">$number</td>';
}

/// The cell of a count of values over their limit, [over], of which a
/// suppression silences [suppressed] and the violation of another limit
/// rule takes over [takenOver].
String overCountCell(
  int over, {
  required int suppressed,
  required int takenOver,
}) {
  if (over == 0) return '<td class="n">0</td>';
  final tags = [
    if (suppressed > 0) '${grouped(suppressed)} suppressed',
    if (takenOver > 0) '${grouped(takenOver)} taken over',
  ];
  final unreported = [for (final tag in tags) '<span class="tag">$tag</span>'];
  return '<td class="n">$overMark${grouped(over)}${unreported.join()}</td>';
}

/// The cell of the place [file] and [line]: the path with the line after
/// a colon.
String placeCell(String file, int line) =>
    '<td class="path">${escaped(file)}<span class="line">:$line</span></td>';

/// The cell of [name], the name of a function or a class, with a place
/// after each dot where a line may break when the name does not fit.
String nameCell(String name) =>
    '<td>${name.split('.').map(escaped).join('.<wbr>')}</td>';

/// The name of [metric] with a capital letter, as a heading writes it.
String headingOf(Metric metric) {
  final label = metric.label;
  return '${label[0].toUpperCase()}${label.substring(1)}';
}

/// The limit of [limit] as a few words: `limit 10` or `no limit`.
String limitWords(MetricLimit limit) => switch (limit.max.max) {
  final max? => 'limit ${grouped(max)}',
  null => 'no limit',
};
