import 'package:assay/assay.dart';
import 'package:assay_cli/src/fingerprint/fingerprint.dart';
import 'package:assay_cli/src/mark/cross_file_mark.dart';
import 'package:assay_cli/src/result/gate_run_facts.dart';
import 'package:assay_cli/src/result/result_baseline.dart';
import 'package:assay_cli/src/result/verdict.dart';
import 'package:meta/meta.dart';

/// A suppression that the change under judgement added.
@immutable
final class NewSuppression {
  /// Creates the record of [suppression], which the change added to [file].
  const NewSuppression({
    required this.file,
    required this.suppression,
    required this.identity,
  });

  /// The path of the file relative to the project root, with forward slashes.
  final String file;

  /// The suppression as the suppression scanner read it.
  final Suppression suppression;

  /// The identity by which the suppression is recognised again after the
  /// code around it has moved, as the comparison with the state before the
  /// change made it. The gate hands a new suppression to an agent once per
  /// session by it.
  final String identity;
}

/// One change of the configuration that the change under judgement made.
@immutable
final class ConfigurationChange {
  /// Creates the record of a configuration change.
  const ConfigurationChange({
    required this.key,
    required this.before,
    required this.after,
  });

  /// The key of the entry, its parts joined by dots, such as
  /// `assay.rules.avoid_dynamic.enabled`.
  final String key;

  /// The value before the change, as JSON holds it; `null` when the entry
  /// was not there.
  final Object? before;

  /// The value after the change, as JSON holds it; `null` when the entry is
  /// gone.
  final Object? after;
}

/// What the gate tells an agent: the ordered text within the budget, and
/// whether there is anything to hand over.
@immutable
final class GateMessage {
  /// Creates a message.
  const GateMessage({
    required this.text,
    required this.deliver,
    required this.counts,
  });

  /// The most characters a message has: about 8,000. The hook protocol of
  /// an agent caps the text a hook hands to the model, and cuts what is over
  /// its cap down to a short preview.
  static const budget = 8000;

  /// The text for the agent: plain text without escape codes.
  final String text;

  /// Whether [text] is to be handed to the agent. It is `false` when the
  /// gate passes and nothing is new since the earlier gate runs of the
  /// session: the agent then stops.
  final bool deliver;

  /// The counts of the first line of [text] by themselves, without the
  /// verdict and the scope before them: what was judged and what was
  /// found, such as `1 blocking, 0 advisory, 1 changed file`. A notice for
  /// the person names them. The result schema does not carry them apart.
  final String counts;
}

/// What only the gate knows of a result: why it fails, what the baseline
/// says, what the change added besides violations, and what is handed to
/// an agent.
@immutable
final class GateDetails {
  /// Creates the gate's part of a result. Its lists are kept in the order
  /// given.
  GateDetails({
    required Iterable<FailureReason> failedBecause,
    required Iterable<Fingerprint> inBaseline,
    required Iterable<BaselineGrowthEntry> baselineGrowth,
    required Iterable<BaselineGrowthRecord> growthRecords,
    required Iterable<NewSuppression> newSuppressions,
    required Iterable<ConfigurationChange> configurationChanges,
    required this.message,
    required this.reportPath,
    CrossFileMark? standing,
    GateRunFacts? run,
  }) : standing = standing ?? CrossFileMark.empty,
       run = run ?? GateRunFacts.none,
       failedBecause = List.unmodifiable(failedBecause),
       inBaseline = Set.unmodifiable(inBaseline),
       baselineGrowth = List.unmodifiable(baselineGrowth),
       growthRecords = List.unmodifiable(growthRecords),
       newSuppressions = List.unmodifiable(newSuppressions),
       configurationChanges = List.unmodifiable(configurationChanges);

  /// The ways in which the gate fails; empty when it passes.
  final List<FailureReason> failedBecause;

  /// The fingerprints of the violations of the result that the baseline
  /// knows.
  final Set<Fingerprint> inBaseline;

  /// The entries the change added to the baseline; in the project
  /// judgement, those added since the commit before the one that is
  /// checked out.
  final List<BaselineGrowthEntry> baselineGrowth;

  /// The growth records that [baselineGrowth] belongs to.
  final List<BaselineGrowthRecord> growthRecords;

  /// The suppressions the change added.
  final List<NewSuppression> newSuppressions;

  /// The changes the change made to the configuration.
  final List<ConfigurationChange> configurationChanges;

  /// What the gate tells an agent.
  final GateMessage message;

  /// The path of the full report, relative to the project root, with
  /// forward slashes, or absolute where it is outside the project: the
  /// console form of the result, with nothing cut.
  final String reportPath;

  /// The results of the cross-file checks that stood at the start of the
  /// change, which the message at turn end leaves out: those of the mark
  /// the change is the change since. Empty in the project judgement.
  final CrossFileMark standing;

  /// What the run of the gate says of itself beside the decision.
  final GateRunFacts run;

  /// These details with [run] as what the run says of itself.
  GateDetails withRun(GateRunFacts run) => GateDetails(
    failedBecause: failedBecause,
    inBaseline: inBaseline,
    baselineGrowth: baselineGrowth,
    growthRecords: growthRecords,
    newSuppressions: newSuppressions,
    configurationChanges: configurationChanges,
    message: message,
    reportPath: reportPath,
    standing: standing,
    run: run,
  );
}
