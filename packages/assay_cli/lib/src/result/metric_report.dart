import 'package:assay_cli/src/coverage/project_coverage.dart';
import 'package:assay_cli/src/duplication/reported_duplication.dart';
import 'package:assay_cli/src/result/metric_values.dart';
import 'package:meta/meta.dart';

/// One value of one metric, where it was measured: in which file, for
/// which function or class, at which place.
typedef MeasuredItem = ({
  String file,
  String? name,
  int line,
  int column,
  MeasuredValue value,
});

/// What the metric report says of one metric over the whole project.
@immutable
final class MetricSummary {
  /// Creates the summary of [metric].
  const MetricSummary({
    required this.metric,
    required this.measured,
    required this.highest,
    required this.overLimit,
    required this.suppressed,
    required this.takenOver,
  });

  /// The metric.
  final Metric metric;

  /// How many functions, classes or files were measured.
  final int measured;

  /// The highest value and where it is, or `null` when nothing was
  /// measured. Of two equal values the first in file and source order.
  final MeasuredItem? highest;

  /// How many values are over their limit, suppressed, taken over or not.
  final int overLimit;

  /// How many of those a suppression silences, which `check` does not
  /// report.
  final int suppressed;

  /// How many of those the violation of another rule takes over, such as
  /// the limit rule of another metric at the same function, which `check`
  /// does not report either.
  final int takenOver;
}

/// The metric report: every metric value of the project, by file, class
/// and function, with the limits the configuration sets and the code lines
/// of each file; the line coverage of its files by a coverage report where
/// one was given; and its duplicated code where the check
/// `duplicated_code` is on.
///
/// It is collected once and handed to every reporter of the metric report
/// unchanged.
@immutable
final class MetricReport {
  /// Creates the report of [files] under [limits], one limit for each
  /// metric, measured in [package], with the line [coverage] where a
  /// coverage report was given and the [duplication] where
  /// `duplicated_code` is on.
  MetricReport({
    required Iterable<MetricLimit> limits,
    required Iterable<FileMetrics> files,
    this.package,
    this.coverage,
    this.duplication,
  }) : limits = List.unmodifiable(limits),
       files = List.unmodifiable(files);

  /// The name of the package that was measured, as its pubspec states it;
  /// `null` when it has no pubspec that states a name.
  final String? package;

  /// The limit of each metric, in the order of the metrics.
  final List<MetricLimit> limits;

  /// The line coverage of the files asked for that are under `lib/`, by
  /// the coverage report `metrics --coverage` was given; `null` when it
  /// was given none. Coverage is a measurement as well: it judges nothing.
  final ProjectCoverage? coverage;

  /// The duplicated code of the files measured that the check
  /// `duplicated_code` reads, those under `lib/` of each package and not
  /// generated, with the copies of their code in every other file it reads
  /// counted; `null` where the check is switched off. A measurement as
  /// well: it judges nothing.
  final ReportedDuplication? duplication;

  /// The values of each file that was measured, in the order of their
  /// paths.
  final List<FileMetrics> files;

  /// The limit the configuration sets for [metric].
  MetricLimit limitOf(Metric metric) => limits.firstWhere(
    (limit) => limit.metric == metric,
    orElse: () => MetricLimit(metric),
  );

  /// Every value of [metric], in file and source order.
  List<MeasuredItem> itemsOf(Metric metric) => [
    for (final file in files) ..._itemsIn(file, metric),
  ];

  /// Every value of [metric], the highest first. Equal values keep their
  /// file and source order.
  List<MeasuredItem> worstFirst(Metric metric) {
    final items = itemsOf(metric).indexed.toList()
      ..sort((a, b) {
        final byValue = b.$2.value.value.compareTo(a.$2.value.value);
        return byValue != 0 ? byValue : a.$1.compareTo(b.$1);
      });
    return [for (final (_, item) in items) item];
  }

  /// The summary of each metric, in the order of the metrics.
  List<MetricSummary> get summaries => [
    for (final metric in Metric.values) summaryOf(metric),
  ];

  /// The summary of [metric].
  MetricSummary summaryOf(Metric metric) {
    final items = worstFirst(metric);
    final over = items.where((item) => item.value.isOverLimit);
    return MetricSummary(
      metric: metric,
      measured: items.length,
      highest: items.firstOrNull,
      overLimit: over.length,
      suppressed: over.where((item) => item.value.suppressed).length,
      takenOver: over.where((item) => item.value.takenOverBy != null).length,
    );
  }

  static Iterable<MeasuredItem> _itemsIn(FileMetrics file, Metric metric) {
    if (metric.unit == MetricUnit.file) {
      return [
        (
          file: file.path,
          name: null,
          line: 1,
          column: 1,
          value: file.fileLength,
        ),
      ];
    }
    final declarations = metric.unit == MetricUnit.function
        ? file.functions
        : file.classes;
    return [
      for (final declaration in declarations)
        if (declaration.values[metric] case final value?)
          (
            file: file.path,
            name: declaration.name,
            line: declaration.line,
            column: declaration.column,
            value: value,
          ),
    ];
  }
}
