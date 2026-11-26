import 'package:assay/assay.dart';
import 'package:assay_cli/src/duplication/gate_duplication.dart';
import 'package:assay_cli/src/duplication/project_duplication.dart';
import 'package:assay_cli/src/duplication/reported_duplication.dart';
import 'package:assay_cli/src/gate/both_engines.dart';
import 'package:assay_cli/src/gate/change_under_judgement.dart';
import 'package:assay_cli/src/gate/duplication_conditions.dart';
import 'package:assay_cli/src/gate/new_lines_of_change.dart';
import 'package:assay_cli/src/gate/whole_project_pass.dart';
import 'package:assay_cli/src/project/project.dart';
import 'package:assay_cli/src/result/condition_outcome.dart';
import 'package:assay_cli/src/result/verdict.dart';
import 'package:meta/meta.dart';

/// The judge of the gate conditions on duplication in the runs of a gate,
/// which the gate is asked to be with `--duplication`, or not.
///
/// Asked, it judges them by the duplicated code that the check
/// `duplicated_code` found in the cross-file pass of a run, once both
/// engines have run, and on a change by the new lines of the changed files
/// as well. Not asked, it measures nothing and lists each condition as not
/// judged, so that the gate on a change, as at the turn end of an agent,
/// judges in the time it took before.
@immutable
final class DuplicationJudge {
  /// Creates the judge, [asked] to judge the conditions or not.
  const DuplicationJudge({required this.asked});

  /// Whether the gate was asked to judge the conditions on duplication.
  final bool asked;

  /// The duplication of the project judgement of [project] under
  /// [configuration], by the pass of [engines].
  DuplicationOfRun ofProject(
    Project project,
    Configuration configuration,
    BothEnginesRun engines,
  ) {
    final (:found, :whyNot) = _found(configuration, engines);
    final duplication = switch (found) {
      final found? => GateDuplication(_shown(project, found)),
      null => null,
    };
    return DuplicationOfRun._(
      duplication,
      judgeDuplicationConditions(
        configuration.gateConditions,
        scope: ResultScope.project,
        duplication: duplication,
        whyNot: whyNot,
      ),
      _notesOf(configuration),
    );
  }

  /// The duplication of the judgement of [changes] in [project] under
  /// [configuration], by the pass of [engines], with the new lines of the
  /// changed files the check read. [changes] is `null` under a
  /// configuration in error, where nothing is measured.
  ///
  /// Throws a `GitFailure` where git does not say what a file held.
  DuplicationOfRun ofChange(
    Project project,
    Configuration configuration,
    ChangeUnderJudgement? changes,
    BothEnginesRun engines,
  ) {
    final (:found, :whyNot) = _found(configuration, engines);
    final duplication = switch ((changes, found)) {
      (final changes?, final found?) => changes.duplicationIn(
        project,
        _shown(project, found),
      ),
      _ => null,
    };
    return DuplicationOfRun._(
      duplication,
      judgeDuplicationConditions(
        configuration.gateConditions,
        scope: ResultScope.changed,
        duplication: duplication,
        whyNot: whyNot,
      ),
      _notesOf(configuration),
    );
  }

  /// Whether the gate runs the cross-file pass on [changes], under
  /// [configuration]: where the change holds a file the checks read, and
  /// else where the judge is asked, the check `duplicated_code` is on and
  /// the configuration writes a condition on duplication, so that the
  /// duplication of the whole project is measured whatever the change
  /// holds. With the check off the conditions are not judged, and the
  /// flag runs no pass that would not run without it. Never under a
  /// configuration in error, where there are no [changes].
  bool runsThePassOn(
    ChangeUnderJudgement? changes,
    Configuration configuration,
  ) {
    final conditions = configuration.gateConditions;
    return changes != null &&
        (changes.holdsWhatTheCrossFileChecksRead ||
            asked &&
                _isOn(configuration) &&
                (conditions.maxDuplicationOnNewLines.value.most != null ||
                    conditions.maxDuplicationOverall.value.most != null));
  }

  /// The duplication that the pass of [engines] found, by the absolute
  /// paths of the files it read, or why there is none to judge by: the
  /// judge was not asked, the check is switched off under
  /// [configuration], or the pass or the check did not run whole.
  ({ProjectDuplication? found, String? whyNot}) _found(
    Configuration configuration,
    BothEnginesRun engines,
  ) {
    final pass = engines.wholeProject?.crossFile;
    final found = pass?.result?.crossFile?.duplication;
    final whyNot = switch (pass) {
      _ when !asked =>
        'the gate was not asked to judge duplication (`--duplication`)',
      _ when !_isOn(configuration) =>
        'the check `duplicated_code` is switched off',
      null => 'the cross-file pass did not run, so no duplication was measured',
      WholeProjectPart(failure: _?) =>
        'the cross-file pass failed, so no duplication was measured',
      _ when found == null =>
        'the check `duplicated_code` failed, so no duplication was measured',
      _ => null,
    };
    return (found: whyNot == null ? found : null, whyNot: whyNot);
  }

  /// [found] as the result shows it: each file by its path relative to the
  /// root of [project].
  static ReportedDuplication _shown(
    Project project,
    ProjectDuplication found,
  ) => ReportedDuplication.of(found, shownAs: project.relativePath);

  /// Whether [configuration] switches the check `duplicated_code` on.
  static bool _isOn(Configuration configuration) =>
      configuration.crossFileCheck(CrossFileCheck.duplicatedCode).enabled.value;

  /// What a person is told of the duplication besides the conditions: that
  /// the judge was asked where [configuration] switches the check off.
  List<String> _notesOf(Configuration configuration) => [
    if (asked && configuration.errors.isEmpty && !_isOn(configuration))
      'Duplication: the check `duplicated_code` is switched off under '
          '`assay.cross_file`, so `--duplication` measures no duplicated code '
          'and judges no condition on it.',
  ];
}

/// What a run of the gate makes of the duplicated code that the check
/// `duplicated_code` found in its cross-file pass, as its
/// [DuplicationJudge] judged it: the duplication, what became of each gate
/// condition on it, and what a person is told of it besides.
@immutable
final class DuplicationOfRun {
  const DuplicationOfRun._(this.duplication, this.conditions, this.notes);

  /// The duplicated code the gate was asked to judge, or `null` where
  /// none was measured.
  final GateDuplication? duplication;

  /// What became of each gate condition on duplication the configuration
  /// writes.
  final List<ConditionOutcome> conditions;

  /// What a person is told of the duplication besides what became of the
  /// conditions.
  final List<String> notes;
}
