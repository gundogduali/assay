import 'package:assay_cli/src/reporters/console_box.dart';
import 'package:assay_cli/src/reporters/console_coverage.dart';
import 'package:assay_cli/src/reporters/console_duplication.dart';
import 'package:assay_cli/src/reporters/console_metric_items.dart';
import 'package:assay_cli/src/reporters/console_page.dart';
import 'package:assay_cli/src/reporters/console_result_head.dart';
import 'package:assay_cli/src/reporters/console_spans.dart';
import 'package:assay_cli/src/reporters/console_style.dart';
import 'package:assay_cli/src/reporters/console_table.dart';
import 'package:assay_cli/src/reporters/console_violations.dart';
import 'package:assay_cli/src/result/metric_report.dart';
import 'package:assay_cli/src/result/metric_values.dart';
import 'package:assay_cli/src/result/result.dart';

/// The metric report as the console reporter writes it, for a person to
/// read, in titled boxes of one width.
///
/// It draws, in this order:
///
/// - the head, titled with the command: the adopted preset and the number
///   of files measured;
/// - the configuration errors, each with its file and its key;
/// - the files that are not measured, each with its compile errors;
/// - the summary: for each metric the limit, how many functions, classes or
///   files were measured, the highest value, and how many values are over
///   their limit, with how many of them a suppression silences and how
///   many the violation of another limit rule takes over;
/// - for each metric its values, the highest first: every value over its
///   limit, and as many more as make ten, see [MetricItems];
/// - where a coverage report was given, the line coverage: the total and
///   the files with the lowest share, see [CoverageBlock];
/// - where the check `duplicated_code` is on, the duplicated code: the
///   total and the files with most duplicated lines, see
///   [DuplicationBlock];
/// - below the last box, one line with the counts.
///
/// A box with nothing in it is left out. Under a configuration error
/// nothing is measured, and the report is the head, the errors and a line
/// that says so.
final class ConsoleMetrics {
  /// Creates the report drawn on [page].
  const ConsoleMetrics(this.page);

  /// What the report is drawn on: its style and its width.
  final ConsolePage page;

  /// The marks and the colour the text is drawn with.
  ConsoleStyle get style => page.style;

  /// [result], a result of the metric report, as text.
  String report(AssayResult result, MetricReport metrics) {
    final errors = result.configuration.errors;
    final head = ResultHead(style);
    final (text, paint) = _closing(result, metrics);
    return page.drawn([
      head.measuredBox(result),
      ?head.configurationErrors([
        for (final error in errors)
          (file: error.file, key: error.key, message: error.message),
      ]),
      if (errors.isEmpty) ...[
        ?ViolationBoxes(style, result).notMeasured(),
        _summary(metrics),
        for (final metric in Metric.values)
          ?MetricItems(style, metrics, metric).box(),
        if (metrics.coverage case final coverage?)
          CoverageBlock(style, coverage).box(),
        if (metrics.duplication case final duplication?)
          DuplicationBlock(style, duplication).box(),
      ],
    ], below: page.lines([Span(text, paint: paint)]));
  }

  /// The box of the summaries of [metrics], one row for each metric.
  ConsoleBox _summary(MetricReport metrics) => ConsoleBox('Metrics', [
    ConsoleTable(
      const [
        TableColumn('Metric'),
        TableColumn.right('Limit'),
        TableColumn.right('Measured'),
        TableColumn.right('Highest'),
        TableColumn.right('Over limit'),
        TableColumn(''),
      ],
      [
        for (final summary in metrics.summaries)
          CellRow([
            Span(summary.metric.label),
            Span('${metrics.limitOf(summary.metric).max.max ?? 'none'}'),
            Span('${summary.measured}'),
            Span('${summary.highest?.value.value ?? '-'}'),
            ..._overLimit(summary),
          ]),
      ],
    ),
  ]);

  /// The cells of [summary] that say how many values are over their limit:
  /// the number, or a dash for a metric that has no limit anywhere, and
  /// the number of those a suppression silences and of those taken over.
  List<Span> _overLimit(MetricSummary summary) {
    if (summary.metric.limitRule == null) return const [Span('-')];
    final over = summary.overLimit;
    final unreported = [
      if (summary.suppressed > 0) '${summary.suppressed} suppressed',
      if (summary.takenOver > 0) '${summary.takenOver} taken over',
    ];
    return [
      Span('$over', paint: over > 0 ? style.yellow : null),
      if (unreported.isNotEmpty)
        Span('(${unreported.join(', ')})', paint: style.dim),
    ];
  }

  /// The last line of the report of [result], which carries [metrics]: the
  /// number of files measured and not measured, and of the values over
  /// their limit; or, under a configuration error, that nothing was
  /// measured. It is the line that standard error writes in the place of
  /// a verdict.
  String closing(AssayResult result, MetricReport metrics) {
    final (text, paint) = _closing(result, metrics);
    return paint(text);
  }

  /// The text of the [closing] line, and what paints it.
  (String, Paint) _closing(AssayResult result, MetricReport metrics) {
    final errors = result.configuration.errors.length;
    if (errors > 0) {
      return (
        '${style.failMark} '
            '${ConsoleStyle.count(errors, 'configuration error')}, nothing '
            'was measured',
        style.red,
      );
    }
    final over = metrics.summaries.fold(
      0,
      (count, summary) => count + summary.overLimit,
    );
    return (
      style.joined([
        '${ConsoleStyle.count(result.filesJudged, 'file')} measured',
        if (result.filesNotJudged > 0) '${result.filesNotJudged} not measured',
        '${ConsoleStyle.count(over, 'value')} over their limit',
      ]),
      style.dim,
    );
  }
}
