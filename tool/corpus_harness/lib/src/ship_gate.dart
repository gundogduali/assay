import 'package:assay/assay.dart';
import 'package:meta/meta.dart';

/// One of the three conditions of the ship gate.
enum ShipGateCondition {
  /// Every report of the rule on the corpus is on a label or adjudicated.
  everyReportAdjudicated,

  /// The rule has at least [ShipGate.minimumReports] reports on the corpus.
  enoughReports,

  /// The false-positive rate of the rule is at or below the ship threshold
  /// of its tier.
  falsePositiveRateWithinThreshold,
}

/// The ship gate of a rule: the conditions under which it ships, and the one
/// place that holds their numbers.
///
/// The numbers are provisional starting values, to be corrected once the
/// corpus is large enough for rates to be stable.
abstract final class ShipGate {
  /// The fewest reports a rule needs on the corpus before it can ship.
  static const minimumReports = 10;

  /// The ship threshold of [tier]: the highest false-positive rate a rule of
  /// that tier may have and still ship, in percent.
  static int thresholdPercentOf(Tier tier) => switch (tier) {
    Tier.blocking => _blockingThresholdPercent,
    Tier.advisory => _advisoryThresholdPercent,
  };

  /// The ship threshold of a blocking rule, in percent.
  static const _blockingThresholdPercent = 5;

  /// The ship threshold of an advisory rule, in percent.
  static const _advisoryThresholdPercent = 20;

  /// A whole, in percent.
  static const _wholeInPercent = 100;

  /// Judges a rule of [tier] that has [reports] reports on the corpus, of
  /// which [notAdjudicated] still lack an adjudication and
  /// [adjudicatedFalse] are adjudicated as false positives.
  ///
  /// The catch rate is no part of it.
  static ShipGateVerdict judge({
    required Tier tier,
    required int reports,
    required int notAdjudicated,
    required int adjudicatedFalse,
  }) => ShipGateVerdict([
    if (notAdjudicated > 0) ShipGateCondition.everyReportAdjudicated,
    if (reports < minimumReports) ShipGateCondition.enoughReports,
    // The rate is `adjudicatedFalse / reports`; compared without dividing.
    if (adjudicatedFalse * _wholeInPercent > thresholdPercentOf(tier) * reports)
      ShipGateCondition.falsePositiveRateWithinThreshold,
  ]);
}

/// Whether a rule meets the ship gate, and which conditions it fails.
@immutable
final class ShipGateVerdict {
  /// Creates a verdict from the conditions that fail.
  ShipGateVerdict(Iterable<ShipGateCondition> failed)
    : failed = List.unmodifiable(failed);

  /// The conditions that fail, in the order [ShipGateCondition] lists them.
  final List<ShipGateCondition> failed;

  /// Whether every condition holds.
  bool get isMet => failed.isEmpty;
}
