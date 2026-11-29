import 'package:assay/assay.dart';
import 'package:assay_cli/src/coverage/coverage_ignores.dart';
import 'package:assay_cli/src/coverage/gate_coverage.dart';
import 'package:assay_cli/src/duplication/gate_duplication.dart';
import 'package:assay_cli/src/fingerprint/fingerprint.dart';
import 'package:assay_cli/src/mark/cross_file_mark.dart';
import 'package:assay_cli/src/result/condition_outcome.dart';
import 'package:assay_cli/src/result/gate_run_facts.dart';
import 'package:assay_cli/src/result/result_baseline.dart';
import 'package:assay_cli/src/result/verdict.dart';
import 'package:assay_cli/src/snapshot/snapshot_comparison.dart';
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
  /// change made it.
  final String identity;
}

/// A coverage-ignore comment that the change under judgement added.
@immutable
final class NewCoverageIgnore {
  /// Creates the record of [ignore], which the change added to [file].
  const NewCoverageIgnore({
    required this.file,
    required this.ignore,
    required this.identity,
  });

  /// The path of the file relative to the project root, with forward slashes.
  final String file;

  /// The comment as the text of the file holds it now.
  final CoverageIgnore ignore;

  /// The identity by which the comment is recognised again after the code
  /// around it has moved, as the comparison with the state before the
  /// change made it.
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

/// What only the gate knows of a result: why it fails, what the baseline
/// says, what the change added besides violations, what became of the
/// gate conditions, with the coverage and the duplication they were judged
/// by, and how the project moved since the snapshots the run was compared
/// with.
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
    required Iterable<NewCoverageIgnore> newCoverageIgnores,
    required Iterable<ConfigurationChange> configurationChanges,
    required this.reportPath,
    this.failsOnAdvisory = false,
    Iterable<ConditionOutcome> conditions = const [],
    this.coverage,
    this.duplication,
    CrossFileMark? standing,
    GateRunFacts? run,
    this.comparison,
  }) : standing = standing ?? CrossFileMark.empty,
       run = run ?? GateRunFacts.none,
       failedBecause = List.unmodifiable(failedBecause),
       inBaseline = Set.unmodifiable(inBaseline),
       baselineGrowth = List.unmodifiable(baselineGrowth),
       growthRecords = List.unmodifiable(growthRecords),
       newSuppressions = List.unmodifiable(newSuppressions),
       newCoverageIgnores = List.unmodifiable(newCoverageIgnores),
       configurationChanges = List.unmodifiable(configurationChanges),
       conditions = List.unmodifiable(conditions);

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

  /// The coverage-ignore comments the change added. They fail nothing.
  final List<NewCoverageIgnore> newCoverageIgnores;

  /// The changes the change made to the configuration.
  final List<ConfigurationChange> configurationChanges;

  /// The path of the full report, relative to the project root, with
  /// forward slashes, or absolute where it is outside the project: the
  /// console form of the result, with nothing cut.
  final String reportPath;

  /// Whether the gate fails on an advisory violation as it does on a
  /// blocking one, as `assay.gate.fail_on_advisory` asks: where it does,
  /// an advisory violation fails it where a blocking one would.
  final bool failsOnAdvisory;

  /// What became of each gate condition the configuration writes, in the
  /// order of the conditions. A failed one fails the gate.
  final List<ConditionOutcome> conditions;

  /// The line coverage by the coverage report the gate was given, or
  /// `null` where it was given none.
  final GateCoverage? coverage;

  /// The duplicated code the gate was asked to judge, or `null` where it
  /// was not asked or the check `duplicated_code` did not run.
  final GateDuplication? duplication;

  /// The whole-project results that stood at the start of the change:
  /// those of the mark the change is the change since, the regions of
  /// duplicated code that hold no new code line of the change, and the
  /// results of the project-file checks that the change did not make.
  /// Empty in the project judgement.
  final CrossFileMark standing;

  /// What the run of the gate says of itself beside the decision.
  final GateRunFacts run;

  /// How the project moved since the snapshots that `--compare-with`
  /// named, or that none was found there; `null` where the run was
  /// compared with none. The Markdown summary alone shows it: the JSON
  /// result does not carry it, and no other report shows it.
  final GateComparison? comparison;

  /// These details with [run] as what the run says of itself.
  GateDetails withRun(GateRunFacts run) => _with(run: run);

  /// These details with [comparison] as what the run says of the snapshots
  /// it was compared with.
  GateDetails withComparison(GateComparison comparison) =>
      _with(comparison: comparison);

  /// These details with [run] and [comparison] where they are given.
  GateDetails _with({GateRunFacts? run, GateComparison? comparison}) =>
      GateDetails(
        failedBecause: failedBecause,
        inBaseline: inBaseline,
        baselineGrowth: baselineGrowth,
        growthRecords: growthRecords,
        newSuppressions: newSuppressions,
        newCoverageIgnores: newCoverageIgnores,
        configurationChanges: configurationChanges,
        reportPath: reportPath,
        failsOnAdvisory: failsOnAdvisory,
        conditions: conditions,
        coverage: coverage,
        duplication: duplication,
        standing: standing,
        run: run ?? this.run,
        comparison: comparison ?? this.comparison,
      );
}
