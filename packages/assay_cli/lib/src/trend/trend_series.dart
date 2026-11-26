/// The series of a trend: what each point holds of one measure, and how its
/// values and their changes are written.
library;

import 'package:assay_cli/src/reporters/console_coverage.dart';
import 'package:assay_cli/src/result/metric_values.dart';
import 'package:assay_cli/src/result/verdict.dart';
import 'package:assay_cli/src/trend/trend.dart';
import 'package:meta/meta.dart';

/// What the values of a series are.
enum SeriesForm {
  /// Whether the gate passed or failed.
  verdict,

  /// A number of things, such as violations.
  count,

  /// A share in percent, shown to a tenth.
  share,

  /// A mean, shown to a tenth.
  mean,
}

/// One value of a series at a point.
@immutable
final class TrendValue {
  /// Creates the value [number], written [text].
  const TrendValue(this.number, this.text);

  /// The value as a number: a count, a share or a mean as it is shown, to
  /// a tenth; 1 for a gate that passed and 0 for one that failed.
  final num number;

  /// The value as it is written, as `72.3%`, `12` or `pass`.
  final String text;
}

/// One series of a trend: one measure, at each point that holds it.
@immutable
final class TrendSeries {
  const TrendSeries._(this.label, this.form, this._valueAt, {this.metric});

  /// The series over each metric that a rule limits: how many values are
  /// over the limit, at each point whose snapshot of `metrics` gives the
  /// metric a limit.
  factory TrendSeries._overLimit(Metric metric) => TrendSeries._(
    '${_capitalized(metric.label)} over limit',
    SeriesForm.count,
    (point) => switch (point.measured?.byMetric[metric]) {
      final aggregate? when aggregate.limit != null => _count(
        aggregate.overLimit,
      ),
      _ => null,
    },
    metric: metric,
  );

  /// What the series is called, as `Line coverage`.
  final String label;

  /// What its values are.
  final SeriesForm form;

  /// The metric the series is of, or `null` for one that is of no metric.
  final Metric? metric;

  final TrendValue? Function(TrendPoint point) _valueAt;

  /// The value of the series at [point], or `null` where the point does not
  /// hold it.
  TrendValue? valueAt(TrendPoint point) => _valueAt(point);

  /// How the series moved from [first] to [last], two of its values, as
  /// `+2`, `-0.2 points` or `no change`; `null` for the verdict of the
  /// gate, which is no number. A share and a mean move by the tenths they
  /// are shown with.
  String? change(TrendValue first, TrendValue last) {
    final unit = switch (form) {
      SeriesForm.verdict => null,
      SeriesForm.count => '',
      SeriesForm.share => ' points',
      SeriesForm.mean => '',
    };
    if (unit == null) return null;
    final tenths =
        (last.number * _tenths).round() - (first.number * _tenths).round();
    if (tenths == 0) return 'no change';
    final sign = tenths > 0 ? '+' : '-';
    final size = form == SeriesForm.count
        ? '${tenths.abs() ~/ _tenths}'
        : (tenths.abs() / _tenths).toStringAsFixed(1);
    return '$sign$size$unit';
  }

  /// Whether the gate passed, at each point with a snapshot of the gate.
  static final gateStatus = TrendSeries._(
    'Gate status',
    SeriesForm.verdict,
    (point) => switch (point.verdict) {
      Verdict.pass => const TrendValue(1, 'pass'),
      Verdict.fail => const TrendValue(0, 'fail'),
      null => null,
    },
  );

  /// The blocking violations the gate found, new and known together.
  static final blocking = TrendSeries._(
    'Blocking violations',
    SeriesForm.count,
    (point) => _count(point.violations?.blocking.total),
  );

  /// The advisory violations the gate found, new and known together.
  static final advisory = TrendSeries._(
    'Advisory violations',
    SeriesForm.count,
    (point) => _count(point.violations?.advisory.total),
  );

  /// The entries in the baseline, at each point where the gate judged.
  static final baseline = TrendSeries._(
    'Entries in the baseline',
    SeriesForm.count,
    (point) => _count(point.baselineSize),
  );

  /// The suppressions of the files the gate judged.
  static final suppressions = TrendSeries._(
    'Suppressions',
    SeriesForm.count,
    (point) => _count(point.violations?.suppressions),
  );

  /// The line coverage, at each point that a coverage report was given.
  static final coverage = TrendSeries._(
    'Line coverage',
    SeriesForm.share,
    (point) => _share(point.coverage?.percent),
  );

  /// The share of duplicated code, at each point that measured it.
  static final duplication = TrendSeries._(
    'Duplicated code',
    SeriesForm.share,
    (point) => _share(point.duplication?.percent),
  );

  /// The mean cognitive complexity of a function, at each point whose
  /// snapshot of `metrics` measured a function.
  static final meanCognitiveComplexity = TrendSeries._(
    'Mean cognitive complexity',
    SeriesForm.mean,
    (point) => switch (point.measured?.byMetric[Metric.cognitiveComplexity]) {
      final aggregate? when aggregate.measured > 0 => _mean(
        aggregate.sum,
        aggregate.measured,
      ),
      _ => null,
    },
    metric: Metric.cognitiveComplexity,
  );

  /// The series of a trend, in their order: the verdict of the gate, its
  /// blocking and its advisory violations, the entries in the baseline,
  /// the suppressions, the line coverage and the duplicated code, how many
  /// values are over the limit of each metric that a rule limits, and the
  /// mean cognitive complexity of a function.
  static final List<TrendSeries> all = List.unmodifiable([
    gateStatus,
    blocking,
    advisory,
    baseline,
    suppressions,
    coverage,
    duplication,
    for (final metric in Metric.values)
      if (metric.limitRule != null) TrendSeries._overLimit(metric),
    meanCognitiveComplexity,
  ]);

  /// The tenths a share and a mean are shown with.
  static const _tenths = 10;
}

TrendValue? _count(int? count) =>
    count == null ? null : TrendValue(count, '$count');

TrendValue? _share(double? percent) => percent == null
    ? null
    : TrendValue(percent, CoverageBlock.percentText(percent));

/// The mean of [measured] values that sum to [sum], to a tenth, a half
/// rounded up.
TrendValue _mean(int sum, int measured) {
  const tenths = 10;
  final mean = (sum * tenths / measured).round() / tenths;
  return TrendValue(mean, mean.toStringAsFixed(1));
}

String _capitalized(String text) =>
    text.isEmpty ? text : '${text[0].toUpperCase()}${text.substring(1)}';
