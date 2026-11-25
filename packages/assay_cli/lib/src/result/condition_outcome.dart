import 'package:assay_cli/src/coverage/file_coverage.dart';
import 'package:meta/meta.dart';

/// What a condition of the gate counts: the new lines of the change under
/// judgement, or every line of the project.
enum ConditionTarget {
  /// The new lines of the changed files: those their before-state does not
  /// hold.
  newLines('new_lines'),

  /// Every line of the project that is measured.
  overall('overall');

  const ConditionTarget(this.key);

  /// The name of the target in the result schema.
  final String key;
}

/// What became of a condition of the gate.
enum ConditionStatus {
  /// The measure reaches the threshold.
  passed('passed'),

  /// The measure is below the threshold: the gate fails.
  failed('failed'),

  /// The condition was not judged, for the reason the outcome gives: it
  /// fails nothing.
  notJudged('not_judged');

  const ConditionStatus(this.key);

  /// The name of the status in the result schema.
  final String key;
}

/// What the gate made of one condition under `assay.gate`: what it
/// measures, its threshold, what was measured and whether it passed.
@immutable
final class ConditionOutcome {
  /// Creates the outcome of the condition on [metric] over [on], whose
  /// threshold is [least] percent.
  const ConditionOutcome({
    required this.metric,
    required this.on,
    required this.least,
    required this.status,
    this.count,
    this.why,
  });

  /// The metric the condition is on, as the result schema names it, such
  /// as `coverage`.
  final String metric;

  /// What the condition counts.
  final ConditionTarget on;

  /// The least percent the measure must reach, as the configuration
  /// writes it.
  final num least;

  /// What became of the condition.
  final ConditionStatus status;

  /// The lines the condition counted and how many of them ran, or `null`
  /// where nothing could be counted: no coverage report was given, or the
  /// report is older than a file it would count.
  final CoverageCount? count;

  /// Why the condition was not judged, in a phrase; `null` for one that
  /// was.
  final String? why;

  /// The share that was measured, in percent rounded down to one decimal,
  /// or `null` where nothing was counted or no counted line is coverable.
  /// It is for showing: the status compares the counts themselves, and a
  /// condition that failed never shows its threshold reached.
  double? get value => count?.percent;
}
