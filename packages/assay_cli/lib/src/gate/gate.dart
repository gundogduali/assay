import 'package:assay/assay.dart';
import 'package:assay_cli/src/changes/git_program.dart';
import 'package:assay_cli/src/engine/engine.dart';
import 'package:assay_cli/src/gate/both_engines.dart';
import 'package:assay_cli/src/gate/change_since.dart';
import 'package:assay_cli/src/gate/change_under_judgement.dart';
import 'package:assay_cli/src/gate/changed_files_origin.dart';
import 'package:assay_cli/src/gate/consulted_baseline.dart';
import 'package:assay_cli/src/gate/gate_input.dart';
import 'package:assay_cli/src/gate/gate_reports.dart';
import 'package:assay_cli/src/gate/gate_run.dart';
import 'package:assay_cli/src/gate/judged_change.dart';
import 'package:assay_cli/src/gate/new_coverage_ignores_of_change.dart';
import 'package:assay_cli/src/gate/open_gate_run.dart';
import 'package:assay_cli/src/gate/recorded_change.dart';
import 'package:assay_cli/src/gate/whole_project_pass.dart';
import 'package:assay_cli/src/project/project.dart';
import 'package:assay_cli/src/result/gate_run_facts.dart';
import 'package:assay_cli/src/result/result_configuration.dart';
import 'package:assay_cli/src/result/verdict.dart';
import 'package:assay_cli/src/second_engine/second_engine.dart';

/// The gate, run on a project: what ties the two engines, the decision and
/// the full report together.
///
/// A run judges with both engines side by side: assay's own
/// engine for assay's rules, and the standard analysis command for the
/// SDK lints and the compile errors. It runs the cross-file checks on the
/// whole project as well, in assay's engine after it has judged: their
/// results are whole-project results, which never fail the gate. It merges
/// what the engines found, decides, and writes the full report under
/// `.dart_tool/assay/` unless it is told where. It edits no source file and applies no fix.
///
/// A run consults the baseline of a project that has a baseline file.
/// It removes the entries that no longer match as it runs: an
/// entry whose file it judged, with the engine responsible for the rule of
/// the entry, and found no violation for; an entry of a cross-file check
/// that ran on the whole project and did not find it, unless its file
/// does not compile; and an entry whose file is gone.
/// The baseline file is the only file of the project the gate writes, and
/// it only removes from it. A baseline file that cannot be read is a
/// configuration error: nothing is judged, and the gate fails.
///
/// A run that fails while the standard analysis command runs stops that
/// command, with every process it started, before it ends.
///
/// A run that could not judge never passes. It throws the
/// `SecondEngineFailure` of a standard analysis command that could not be
/// run or did not end within its time limit, the [GitFailure] of a git that
/// did not say which files changed.
final class Gate {
  /// Creates the gate that judges with [rules] and with the second engine
  /// that [secondEngine] makes for them. [git] is how git is run. [fullReport] is the path the full report is written
  /// to, absolute or relative to the project root; it is the gate's own
  /// path under `.dart_tool/assay/reports/` unless given.
  Gate({
    required this.rules,
    required SecondEngine Function(RuleRegistry rules) secondEngine,
    this.git = const GitProgram(),
    this.fullReport,
  }) : _engines = BothEngines(rules: rules, secondEngine: secondEngine);

  /// The name of the command a result of the gate names.
  static const command = 'gate';

  /// The rules of assay the gate judges with.
  final RuleRegistry rules;

  final BothEngines _engines;

  /// How the gate runs git.
  final GitProgram git;

  /// The path the full report is written to, as the caller chose it, or
  /// `null` for the gate's own path.
  final String? fullReport;

  /// The project judgement: judges every file of [project] with both
  /// engines, against the baseline. It is the judgement of CI.
  ///
  /// A violation whose fingerprint is in the baseline is known and does
  /// not fail the gate; a blocking violation that is not in it does, and
  /// so does a file that does not compile, which is never in a baseline.
  /// The results of the cross-file checks are known or new as well, and
  /// fail nothing.
  ///
  /// The result says how the baseline grew, which fails nothing here. In a
  /// repository it is the entries that are in the baseline now and were
  /// not in the commit before the one that is checked out. Where there is
  /// no such commit to read, in a project in no repository, at the first
  /// commit and in a clone that holds no earlier one, it is the growth
  /// records of the baseline file.
  Future<GateRun> judgeProject(Project project) async {
    final run = OpenGateRun(project, fullReport: fullReport);
    final configuration = project.readConfiguration(rules);
    final (:baseline, :errors) = run.baselineFile.readOrError();
    final judged = await _engines.judge(
      project,
      configuration,
      command: JudgingCommand(
        command,
        otherConfigurationErrors: errors,
        crossFile: true,
      ),
    );
    final analysis = judged.merged();
    final consulted = baseline == null || !judged.ran
        ? null
        : run.consulted(
            baseline,
            judged,
            analysis,
            grownSince: baselineAtThePreviousCommit(project, git: git),
          );
    final input = GateInput(
      scope: ResultScope.project,
      analysis: analysis,
      reportPath: run.reportPathOr(
        GateReports.pathOf(scope: ResultScope.project),
      ),
      packagesNotFetched: run.packagesNotFetched(configuration),
      baseline: consulted?.forTheDecision,
      wholeProject: judged.wholeProject?.resultsOfTheProject,
    );
    return run.reported(
      run.decided(judged, input, consulted: consulted),
      GateRunFacts(
        crossFilePass: WholeProjectRun.statusOf(judged.wholeProject),
        notes: [...?judged.wholeProject?.notes],
      ),
    );
  }

  /// The judgement of a change: judges the changed files of [project] with
  /// both engines.
  ///
  /// The configuration is loaded, and when it is in error the gate fails
  /// with the error and judges nothing. The changed files are found, and
  /// of them the Dart files of the project that the configuration does not
  /// exclude are kept. The two engines run on those and what they found is
  /// merged. A changed Dart file that should be among them and is not is
  /// never left out: it is not judged, and fails the gate with the reason.
  /// The new suppressions and the new coverage-ignore comments are found,
  /// by comparing the changed files with their before-state; neither fails
  /// the gate. The baseline is checked for growth. The
  /// cross-file checks run on the whole project where the change holds a
  /// file they read (see [ChangeUnderJudgement]), and their results pass
  /// through the baseline and are marked where they stood at the start of
  /// the change: they and the files the change did not touch that do not
  /// compile are whole-project results, which fail nothing. Then the gate
  /// decides and writes the full report. With no changed file to judge
  /// neither engine is run, and the gate passes unless the baseline grew.
  ///
  /// The baseline does not apply to a changed file: a blocking violation
  /// in one fails the gate also when the baseline knows it, and is marked
  /// as such. What the change added to the baseline fails the gate,
  /// whichever way the entries got there: every entry the baseline holds
  /// now and did not hold before the change. An entry that this run
  /// removes because it no longer matches is not one the baseline holds
  /// now, and removing entries is never growth. Where the baseline before
  /// the change cannot be read, it is not known what was added, and no
  /// entry counts as added; the run says so among its notes.
  ///
  /// The changes the change made to the configuration are found as well:
  /// the configuration now against the one before the change. They are
  /// listed and fail nothing. A configuration that is in error fails the
  /// gate as a configuration error, and is compared with nothing: its
  /// changes are listed once it is valid again. Where the root options
  /// file was there before the change and could not be read, it is not
  /// known what the change did to the configuration, and none is listed;
  /// the run says so among its notes.
  ///
  /// [since] says what the change is the change since: a mark of the
  /// project or a commit, see [ChangeSince], which also gives the
  /// baseline, the configuration and the cross-file results before the
  /// change. Without it the change is what differs from the commit that is
  /// checked out, read from git, and nothing stood before it.
  ///
  /// Throws a [NoChangeToJudge] when nothing says what the change is.
  Future<GateRun> judgeChanges(Project project, {ChangeSince? since}) async {
    final run = OpenGateRun(project, fullReport: fullReport);
    ChangedFilesOrigin originUnder(Configuration configuration) =>
        since?.originIn(project, git: git, configuration: configuration) ??
        changedFilesOriginOf(project, git: git);
    final judged = await _judgedChange(run, originUnder);
    return _decided(
      run,
      judged,
      since,
      origin: () => originUnder(judged.configuration),
    );
  }

  /// Judges the change for the run [run] with both engines, against the
  /// baseline, with its changed files from where [originUnder] says under
  /// a configuration: everything the judgement of a change finds before it
  /// decides.
  Future<JudgedChange> _judgedChange(
    OpenGateRun run,
    ChangedFilesOrigin Function(Configuration configuration) originUnder,
  ) async {
    final project = run.project;
    final configuration = project.readConfiguration(rules);
    final (:baseline, :errors) = run.baselineFile.readOrError();
    final changes = configuration.errors.isEmpty && errors.isEmpty
        ? ChangeUnderJudgement.of(
            project,
            configuration,
            originUnder(configuration),
          )
        : null;
    final engines = await _engines.judge(
      project,
      configuration,
      command: _commandFor(changes, errors),
      // None under a configuration in error, where there are no changes.
      only: changes?.toJudge ?? const FilesToJudge([]),
    );
    final analysis = engines.merged();
    return JudgedChange(
      configuration: configuration,
      changes: changes,
      engines: engines,
      analysis: analysis,
      newSuppressions: changes?.newSuppressionsIn(project) ?? const [],
      newCoverageIgnores: changes?.newCoverageIgnoresIn(project) ?? const [],
      configurationBefore: changes?.configurationBefore(project, rules),
      consulted: changes == null || baseline == null
          ? null
          : run.consulted(
              baseline,
              engines,
              analysis,
              grownSince: (
                before: changes.source.baselineBefore(),
                commit: null,
              ),
            ),
    );
  }

  /// The command the engines judge [changes] for, which found [errors]
  /// itself: the gate, with the cross-file checks where they read a file of
  /// the change.
  static JudgingCommand _commandFor(
    ChangeUnderJudgement? changes,
    List<ResultConfigurationError> errors,
  ) => JudgingCommand(
    command,
    otherConfigurationErrors: errors,
    crossFile: changes?.holdsWhatTheCrossFileChecksRead ?? false,
  );

  /// Decides the gate for [judged], the change since what [since] names, as
  /// the run [run] judged it, and writes the full report. [origin] gives
  /// where the changed files come from now, for the record of the change,
  /// where the paths have to be asked for again.
  GateRun _decided(
    OpenGateRun run,
    JudgedChange judged,
    ChangeSince? since, {
    required ChangedFilesOrigin Function() origin,
  }) {
    final project = run.project;
    final changes = judged.changes;
    final changedFiles = {...?changes?.judged, ...?changes?.couldNotBeJudged};
    final input = GateInput(
      scope: ResultScope.changed,
      analysis: judged.analysis,
      reportPath: run.reportPathOr(
        GateReports.pathOf(scope: ResultScope.changed),
      ),
      changedFiles: changedFiles,
      newSuppressions: judged.newSuppressions,
      newCoverageIgnores: judged.newCoverageIgnores,
      packagesNotFetched: run.packagesNotFetched(judged.configuration),
      configurationChanges: judged.configurationChanges,
      baseline: judged.consulted?.forTheDecision,
      wholeProject: judged.engines.wholeProject?.resultsBeside(changedFiles),
      standing: since?.standing,
    );
    final decided = run.decided(
      judged.engines,
      input,
      consulted: judged.consulted,
    );
    return run.reported(
      decided,
      GateRunFacts(
        change: recordedChange(project, judged, origin: origin),
        crossFilePass: WholeProjectRun.statusOf(judged.engines.wholeProject),
        notes: judged.notesOf(decided.outcome.result),
        warnings: [?changes?.warning],
        sinceOptions: [...?since?.options],
      ),
    );
  }
}
