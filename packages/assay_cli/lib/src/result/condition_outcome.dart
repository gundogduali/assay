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

/// Which side of its threshold a condition of the gate passes on.
enum ConditionBound {
  /// A floor: the measure passes where it reaches the threshold, as the
  /// line coverage does.
  least('least'),

  /// A ceiling: the measure passes where it stays within the threshold, as
  /// the share of duplicated code does.
  most('most');

  const ConditionBound(this.key);

  /// The name of the bound in the result schema: the field that holds the
  /// threshold.
  final String key;
}

/// What became of a condition of the gate.
enum ConditionStatus {
  /// The measure is on the side of the threshold that passes: at least a
  /// floor, at most a ceiling.
  passed('passed'),

  /// The measure is on the other side of the threshold: the gate fails.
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
  /// threshold is [threshold] percent, a floor or a ceiling as [bound]
  /// says.
  const ConditionOutcome({
    required this.metric,
    required this.on,
    required this.bound,
    required this.threshold,
    required this.status,
    this.value,
    this.decimals = 1,
    this.linesToChange,
    this.why,
  });

  /// The metric the condition is on, as the result schema names it, such
  /// as `coverage`.
  final String metric;

  /// What the condition counts.
  final ConditionTarget on;

  /// Whether [threshold] is the least share the measure must reach or the
  /// largest it may reach.
  final ConditionBound bound;

  /// The threshold, in percent, as the configuration writes it.
  final num threshold;

  /// What became of the condition.
  final ConditionStatus status;

  /// The share that was measured, in percent rounded to [decimals]
  /// decimals away from the side that passes: down for a floor, up for a
  /// ceiling; `null` where nothing was counted or no line was there to
  /// count. It is for showing: the status compares the counts themselves,
  /// and a condition is never shown on the other side of its threshold
  /// than the one it is on, so one that failed never shows its threshold
  /// met, and one that passed never shows it missed.
  final double? value;

  /// The decimals [value] is rounded to and shown with: as many as the
  /// decimal form of [threshold] writes, and at least one.
  final int decimals;

  /// How many lines would have to change for the condition to pass: more
  /// lines covered for a floor, fewer lines duplicated for a ceiling; none
  /// where it passes, and `null` where nothing was counted.
  final int? linesToChange;

  /// Why the condition was not judged, in a phrase; `null` for one that
  /// was.
  final String? why;
}
