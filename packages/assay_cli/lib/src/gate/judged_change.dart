import 'package:assay/assay.dart';
import 'package:assay_cli/src/changes/configuration_changes.dart';
import 'package:assay_cli/src/gate/both_engines.dart';
import 'package:assay_cli/src/gate/change_under_judgement.dart';
import 'package:assay_cli/src/gate/consulted_baseline.dart';
import 'package:assay_cli/src/gate/coverage_of_run.dart';
import 'package:assay_cli/src/gate/duplication_of_run.dart';
import 'package:assay_cli/src/mark/cross_file_mark.dart';
import 'package:assay_cli/src/result/condition_outcome.dart';
import 'package:assay_cli/src/result/gate_details.dart';
import 'package:assay_cli/src/result/result.dart';

/// What a run of the gate on a change found before it decides: the change
/// under judgement, what the two engines made of it, and what the run made
/// of the baseline.
final class JudgedChange {
  /// Creates the record of a change that was judged.
  JudgedChange({
    required this.configuration,
    required this.configurationBefore,
    required this.changes,
    required this.engines,
    required this.analysis,
    required this.newSuppressions,
    required this.newCoverageIgnores,
    required this.consulted,
    required this.coverageOfRun,
    required this.duplicationOfRun,
    required this.standing,
  });

  /// The configuration the change was judged under.
  final Configuration configuration;

  /// The configuration before the change, or `null` where there is none
  /// to compare [configuration] with: under a configuration in error,
  /// which is compared with nothing, and where the root options file could
  /// not be read before the change.
  final Configuration? configurationBefore;

  /// What the change changed in the configuration: none where there is no
  /// [configurationBefore].
  List<ConfigurationChange> get configurationChanges =>
      switch (configurationBefore) {
        final before? => configurationChangesBetween(before, configuration),
        null => const [],
      };

  /// The changed files, or `null` under a configuration in error, where
  /// they are not asked for and nothing is judged.
  final ChangeUnderJudgement? changes;

  /// What the two engines found in the changed files the gate judges.
  final BothEnginesRun engines;

  /// The merged analysis result of [engines].
  final AssayResult analysis;

  /// The suppressions the change added.
  final List<NewSuppression> newSuppressions;

  /// The coverage-ignore comments the change added.
  final List<NewCoverageIgnore> newCoverageIgnores;

  /// What the run made of the baseline, or `null` when it consulted none.
  final ConsultedBaseline? consulted;

  /// The line coverage of the change by the coverage report the gate was
  /// given, none where it was given none and under a configuration in
  /// error, and what became of the gate conditions.
  final CoverageOfRun coverageOfRun;

  /// The duplicated code of the change, none where the gate was not asked
  /// to judge it, and what became of the conditions on it.
  final DuplicationOfRun duplicationOfRun;

  /// The whole-project results that stood at the start of the change:
  /// those of the mark the change is the change since, but for the regions
  /// of duplicated code, which stood unless they hold a new code line of
  /// the change, and the results of the project-file checks, which stood
  /// unless the change made them (see `StandingResultsOfChange.standingIn`).
  final CrossFileMark standing;

  /// What became of each gate condition the configuration writes: those
  /// on coverage, then those on duplication.
  List<ConditionOutcome> get conditions => [
    ...coverageOfRun.conditions,
    ...duplicationOfRun.conditions,
  ];

  /// The paths of the change, or `null` where they have to be asked for
  /// again. Under a configuration in error the changed files were not
  /// asked for. So they have to be when this run removed entries from the
  /// baseline: the baseline file is a file of the change, and what it
  /// holds now is what the next run finds.
  ChangedPaths? get paths {
    final consulted = this.consulted;
    return consulted != null && consulted.removed > 0 ? null : changes?.paths;
  }

  /// What a person is told of the run besides [result], what the gate
  /// decided for it: where the changed files came from and how many of
  /// them are judged, that it is not known what the change added to the
  /// baseline, where it is not, that it is not known what the change did to
  /// the configuration, where the root options file could not be read
  /// before it, what kept the cross-file checks from running, where the
  /// change holds a file, or from running whole, what the coverage report
  /// leaves aside, where the gate was given one, and that the check of
  /// duplicated code is off, where the gate was asked to judge it.
  List<String> notesOf(AssayResult result) {
    final consulted = this.consulted;
    final changes = this.changes;
    return [
      ?changes?.noteOf(result),
      if (consulted != null && !consulted.beforeIsKnown)
        _baselineBeforeNotKnown,
      if (changes != null && configurationBefore == null)
        _configurationBeforeNotRead,
      if (changes != null &&
          engines.wholeProject?.crossFile == null &&
          !changes.holdsWhatTheCrossFileChecksRead &&
          [...changes.changed, ...changes.deleted].isNotEmpty)
        _nothingForTheCrossFileChecks,
      ...?engines.wholeProject?.notes,
      ...coverageOfRun.notes,
      ...duplicationOfRun.notes,
    ];
  }

  /// What a run on a change says when the change holds no file that the
  /// cross-file checks read, so that they did not run.
  static const _nothingForTheCrossFileChecks =
      'Cross-file checks: not run, as the change holds no file they read: '
      'no Dart file, and no YAML, JSON or ARB file. What they would find is '
      'what they found before the change.';

  /// What a run on a change says when it cannot tell what the change added
  /// to the baseline.
  static const _baselineBeforeNotKnown =
      'Baseline: what the baseline held before the change cannot be read, '
      'so it is not known which entries the change added, and none counts '
      'as added.';

  /// What a run on a change says when it has no configuration to compare
  /// the one of now with, because the root options file could not be read
  /// before the change.
  static const _configurationBeforeNotRead =
      'Configuration: the root options file could not be read before the '
      'change, so it is not known what the change did to the configuration, '
      'and no configuration change is listed.';
}
