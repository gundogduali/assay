import 'package:assay_cli/src/coverage/gate_coverage.dart';
import 'package:assay_cli/src/duplication/gate_duplication.dart';
import 'package:assay_cli/src/fingerprint/fingerprint.dart';
import 'package:assay_cli/src/mark/cross_file_mark.dart';
import 'package:assay_cli/src/result/condition_outcome.dart';
import 'package:assay_cli/src/result/gate_details.dart';
import 'package:assay_cli/src/result/result.dart';
import 'package:assay_cli/src/result/result_baseline.dart';
import 'package:assay_cli/src/result/result_configuration.dart';
import 'package:assay_cli/src/result/result_file.dart';
import 'package:assay_cli/src/result/result_violation.dart';
import 'package:assay_cli/src/result/verdict.dart';
import 'package:meta/meta.dart';

/// What the baseline says about a judgement of the gate.
@immutable
final class GateBaseline {
  /// Creates the state of a baseline. Its lists are kept in the order given.
  GateBaseline({
    Iterable<Fingerprint> known = const [],
    Iterable<BaselineGrowthEntry> growth = const [],
    Iterable<BaselineGrowthRecord> growthRecords = const [],
  }) : known = Set.unmodifiable(known),
       growth = List.unmodifiable(growth),
       growthRecords = List.unmodifiable(growthRecords);

  /// The fingerprints of the violations of the judgement that the baseline
  /// knows.
  final Set<Fingerprint> known;

  /// The entries that are in the baseline now and were not before the
  /// change under judgement. They fail the gate on a change. In the
  /// project judgement, which judges no change, they are the entries that
  /// were not in the baseline at the commit before the one that is checked
  /// out, and are reported only.
  final List<BaselineGrowthEntry> growth;

  /// The growth records that [growth] belongs to.
  final List<BaselineGrowthRecord> growthRecords;
}

/// The whole-project results of a judgement: what the cross-file and the
/// project-file checks found, on a change also in files the change did not
/// touch. They are reported and never fail the gate.
@immutable
final class WholeProjectResults {
  /// Creates the whole-project results. Its lists are kept in the order
  /// given.
  WholeProjectResults({
    Iterable<ResultViolation> violations = const [],
    Iterable<CompileError> compileErrors = const [],
  }) : violations = List.unmodifiable(violations),
       compileErrors = List.unmodifiable(compileErrors);

  /// No whole-project result.
  static final WholeProjectResults none = WholeProjectResults();

  /// The results of the cross-file and the project-file checks, those the
  /// baseline knows among them, which the result marks as such.
  final List<ResultViolation> violations;

  /// The compile errors in files the change did not touch.
  final List<CompileError> compileErrors;
}

/// Everything a decision of the gate is made from.
@immutable
final class GateInput {
  /// Creates the input of one decision.
  ///
  /// [scope] is [ResultScope.changed] for the judgement of a change and
  /// [ResultScope.project] for the project judgement; the gate judges no
  /// given paths, so [ResultScope.paths] is an [ArgumentError].
  GateInput({
    required ResultScope scope,
    required this.analysis,
    required this.reportPath,
    Iterable<String> changedFiles = const [],
    Iterable<NewSuppression> newSuppressions = const [],
    Iterable<NewCoverageIgnore> newCoverageIgnores = const [],
    Iterable<ConfigurationChange> configurationChanges = const [],
    this.baseline,
    WholeProjectResults? wholeProject,
    Iterable<ResultConfigurationError> configurationErrors = const [],
    this.packagesNotFetched = false,
    this.failsOnAdvisory = false,
    CrossFileMark? standing,
    Iterable<ConditionOutcome> conditions = const [],
    this.coverage,
    this.duplication,
  }) : scope = _ofTheGate(scope),
       changedFiles = Set.unmodifiable(changedFiles),
       newSuppressions = List.unmodifiable(newSuppressions),
       newCoverageIgnores = List.unmodifiable(newCoverageIgnores),
       configurationChanges = List.unmodifiable(configurationChanges),
       wholeProject = wholeProject ?? WholeProjectResults.none,
       configurationErrors = List.unmodifiable(configurationErrors),
       standing = standing ?? CrossFileMark.empty,
       conditions = List.unmodifiable(conditions);

  /// [scope], which is one the gate judges: the changed files or the
  /// project.
  static ResultScope _ofTheGate(ResultScope scope) => scope == ResultScope.paths
      ? throw ArgumentError.value(
          scope,
          'scope',
          'The gate judges the changed files or the project.',
        )
      : scope;

  /// What the gate judges: the changed files, on a change, or the project.
  final ResultScope scope;

  /// The merged analysis result: the files with their status, the compile
  /// errors, and the violations of assay's engine and of the standard
  /// analysis command together, with the configuration they were found
  /// under. Its command, its scope and its verdict are not read.
  ///
  /// It need not be tidy. A compile error that both engines reported counts
  /// once; a file with a compile error is not judged whatever its status
  /// says, and the violations in it are dropped; and on a change whatever
  /// is in a file that is not a changed file is left out.
  final AssayResult analysis;

  /// The path the full report is written to, relative to the project root,
  /// with forward slashes. The decision names it and writes nothing.
  final String reportPath;

  /// The changed files of the change under judgement, each by its path
  /// relative to the project root, with forward slashes. Not read in the
  /// project judgement.
  final Set<String> changedFiles;

  /// The suppressions the change added.
  final List<NewSuppression> newSuppressions;

  /// The coverage-ignore comments the change added. Not read in the project
  /// judgement, which judges no change.
  final List<NewCoverageIgnore> newCoverageIgnores;

  /// The changes the change made to the configuration.
  final List<ConfigurationChange> configurationChanges;

  /// What the baseline says, or `null` when no baseline was consulted.
  final GateBaseline? baseline;

  /// The whole-project results.
  final WholeProjectResults wholeProject;

  /// The configuration errors that something else than the analysis found,
  /// such as a baseline file that cannot be read. Those of the
  /// configuration of [analysis] count as well.
  final List<ResultConfigurationError> configurationErrors;

  /// Whether the configuration is in error because the packages of the
  /// project are not fetched: the package that holds the presets cannot be
  /// resolved, so the preset the project adopts cannot be read. The message
  /// then says to fetch them, where it would say to correct the
  /// configuration; the gate fails on the configuration error all the same.
  final bool packagesNotFetched;

  /// Whether the gate fails on an advisory violation where a blocking one
  /// would fail it, as `assay.gate.fail_on_advisory` asks.
  final bool failsOnAdvisory;

  /// The whole-project results that stood at the start of the change: the
  /// result marks them, and the full report lists them. Not read in the
  /// project judgement.
  final CrossFileMark standing;

  /// What became of each gate condition the configuration writes: those
  /// on coverage, then those on duplication. A failed one fails the gate;
  /// under a configuration in error, where nothing is judged, none is
  /// read.
  final List<ConditionOutcome> conditions;

  /// The line coverage by the coverage report the gate was given, or
  /// `null` where it was given none. Under a configuration in error it is
  /// not read.
  final GateCoverage? coverage;

  /// The duplicated code the gate was asked to judge, or `null` where it
  /// was not asked or the check `duplicated_code` did not run. Under a
  /// configuration in error it is not read.
  final GateDuplication? duplication;
}
