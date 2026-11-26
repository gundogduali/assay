import 'package:assay_cli/src/reporters/console_coverage.dart';
import 'package:assay_cli/src/reporters/console_duplication.dart';
import 'package:assay_cli/src/reporters/console_metric_items.dart';
import 'package:assay_cli/src/reporters/console_rows.dart';
import 'package:assay_cli/src/reporters/console_style.dart';
import 'package:assay_cli/src/result/metric_report.dart';
import 'package:assay_cli/src/result/metric_values.dart';
import 'package:assay_cli/src/result/result.dart';
import 'package:assay_cli/src/result/result_file.dart';
import 'package:assay_cli/src/result/verdict.dart';

/// The metric report as the console reporter writes it, for a person to
/// read.
///
/// It prints, in this order:
///
/// - one line with the command, the adopted preset and the number of files
///   measured;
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
/// - one line with the counts.
///
/// A block with nothing in it is left out. Under a configuration error
/// nothing is measured, and the report is the first line, the errors and
/// a line that says so.
final class ConsoleMetrics {
  /// Creates the report in [style].
  const ConsoleMetrics(this.style);

  /// The marks and the colour the text is drawn with.
  final ConsoleStyle style;

  /// The column in which the chip of a file or a metric stands.
  static const chipColumn = 41;

  /// The width of the column of the names of the metrics in the summary.
  static const _labelWidth = 21;

  /// [result], a result of the metric report, as text.
  String report(AssayResult result, MetricReport metrics) {
    final errors = result.configuration.errors;
    final blocks = [
      _head(result),
      ?style.configurationErrors([
        for (final error in errors)
          (file: error.file, key: error.key, message: error.message),
      ]),
      if (errors.isEmpty) ...[
        for (final file in sortedByKey(result.files, (file) => file.path))
          if (file.status == FileStatus.notJudged)
            _notMeasured(file.path, result.compileErrors),
        _summary(metrics),
        for (final metric in Metric.values)
          ?MetricItems(style, metrics, metric).block(),
        if (metrics.coverage case final coverage?)
          CoverageBlock(style, coverage).block(),
        if (metrics.duplication case final duplication?)
          DuplicationBlock(style, duplication).block(),
      ],
      closing(result, metrics),
    ];
    return '${blocks.join('\n\n')}\n';
  }

  String _head(AssayResult result) {
    final configuration = result.configuration;
    final preset = configuration.preset;
    final files = ConsoleStyle.count(result.filesJudged, 'file');
    final parts = [
      if (preset == null)
        'no preset'
      else if (configuration.presetIsDevelopmentVariant)
        '${ConsoleStyle.shown(preset)} (development variant)'
      else
        ConsoleStyle.shown(preset),
      if (result.scope == ResultScope.paths)
        '$files in the given paths'
      else
        files,
    ];
    return '${style.bold('assay ${result.command}')}'
        '${style.dim('${style.separator}${style.joined(parts)}')}';
  }

  /// The block of [file], which is not measured, with its compile errors
  /// among [compileErrors].
  String _notMeasured(String file, List<CompileError> compileErrors) {
    final errors = compileErrors.where((error) => error.file == file).toList()
      ..sort((a, b) => compareRanges(a.range, b.range));
    final width = widthOfPlaces(errors.map((error) => error.range));
    final chip = style.joined([
      'not measured',
      ConsoleStyle.count(errors.length, 'compile error'),
    ]);
    return [
      style.heading(file, style.yellow('[$chip]'), column: chipColumn),
      for (final error in errors) ...[
        '  ${style.yellow(style.noticeMark)} ${placeOf(error.range, width)}  '
            '${ConsoleStyle.shown(error.code)}',
        ...style.wrapped(error.message, first: belowTheName(width)),
      ],
    ].join('\n');
  }

  /// The table of the summaries of [metrics], one row for each metric.
  String _summary(MetricReport metrics) {
    String row(List<String> cells) => [
      cells.first.padRight(_labelWidth),
      for (final (index, cell) in cells.skip(1).indexed)
        '${' ' * (_headings[index + 1].length - ConsoleStyle.columnsOf(cell))}'
            '$cell',
    ].join('  ').trimRight();

    return [
      style.dim(row(_headings)),
      for (final summary in metrics.summaries)
        row([
          summary.metric.label,
          '${metrics.limitOf(summary.metric).max.max ?? 'none'}',
          '${summary.measured}',
          '${summary.highest?.value.value ?? '-'}',
          _overLimit(summary),
        ]),
    ].join('\n');
  }

  static const _headings = [
    'Metric',
    'limit',
    'measured',
    'highest',
    'over limit',
  ];

  /// The cell of [summary] that says how many values are over their limit:
  /// the number, with the number of those a suppression silences and of
  /// those taken over; a dash for a metric that has no limit anywhere.
  String _overLimit(MetricSummary summary) {
    if (summary.metric.limitRule == null) return '-';
    final over = '${summary.overLimit}';
    final painted = summary.overLimit > 0 ? style.yellow(over) : over;
    final unreported = [
      if (summary.suppressed > 0) '${summary.suppressed} suppressed',
      if (summary.takenOver > 0) '${summary.takenOver} taken over',
    ];
    if (unreported.isEmpty) return painted;
    return '$painted (${unreported.join(', ')})';
  }

  /// The last line of the report of [result], which carries [metrics]: the
  /// number of files measured and not measured, and of the values over
  /// their limit; or, under a configuration error, that nothing was
  /// measured.
  String closing(AssayResult result, MetricReport metrics) {
    final errors = result.configuration.errors.length;
    if (errors > 0) {
      return style.red(
        '${style.failMark} '
        '${ConsoleStyle.count(errors, 'configuration error')}, nothing was '
        'measured',
      );
    }
    final over = metrics.summaries.fold(
      0,
      (count, summary) => count + summary.overLimit,
    );
    return style.dim(
      style.joined([
        '${ConsoleStyle.count(result.filesJudged, 'file')} measured',
        if (result.filesNotJudged > 0) '${result.filesNotJudged} not measured',
        '${ConsoleStyle.count(over, 'value')} over their limit',
      ]),
    );
  }
}
