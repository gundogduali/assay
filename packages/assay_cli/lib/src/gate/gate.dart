import 'package:assay/assay.dart';
import 'package:assay_cli/src/changes/git_program.dart';
import 'package:assay_cli/src/engine/engine.dart';
import 'package:assay_cli/src/gate/both_engines.dart';
import 'package:assay_cli/src/gate/change_since.dart';
import 'package:assay_cli/src/gate/change_under_judgement.dart';
import 'package:assay_cli/src/gate/changed_files_origin.dart';
import 'package:assay_cli/src/gate/consulted_baseline.dart';
import 'package:assay_cli/src/gate/delivered_record.dart';
import 'package:assay_cli/src/gate/gate_input.dart';
import 'package:assay_cli/src/gate/gate_reports.dart';
import 'package:assay_cli/src/gate/gate_run.dart';
import 'package:assay_cli/src/gate/judged_change.dart';
import 'package:assay_cli/src/gate/observed_session.dart';
import 'package:assay_cli/src/gate/open_gate_run.dart';
import 'package:assay_cli/src/gate/recorded_change.dart';
import 'package:assay_cli/src/gate/turn_end_answer.dart';
import 'package:assay_cli/src/gate/whole_project_pass.dart';
import 'package:assay_cli/src/mark/cross_file_mark.dart';
import 'package:assay_cli/src/project/project.dart';
import 'package:assay_cli/src/result/gate_run_facts.dart';
import 'package:assay_cli/src/result/result_configuration.dart';
import 'package:assay_cli/src/result/verdict.dart';
import 'package:assay_cli/src/second_engine/second_engine.dart';
import 'package:assay_cli/src/session/session_store.dart';

/// The gate, run on a project: what ties the two engines, the decision and
/// the full report together.
///
/// A run judges with both engines side by side: assay's own
/// engine for assay's rules, and the standard analysis command for the
/// SDK lints and the compile errors. It runs the cross-file checks on the
/// whole project as well, in assay's engine after it has judged: their
/// results are whole-project results, which never fail the gate. It merges
/// what the engines found, decides, and writes the full report under
/// `.dart_tool/assay/`, where the state of a session is kept as well. It
/// edits no source file and applies no fix.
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
/// did not say which files changed, and a [SessionStoreException] when the
/// state of a session cannot be read.
final class Gate {
  /// Creates the gate that judges with [rules] and with the second engine
  /// that [secondEngine] makes for them. [now] gives the moment a session
  /// is first observed at, which is the clock's unless given, and [git] is
  /// how git is run. [fullReport] is the path the full report is written
  /// to, absolute or relative to the project root; it is the gate's own
  /// path under `.dart_tool/assay/reports/` unless given.
  Gate({
    required this.rules,
    required SecondEngine Function(RuleRegistry rules) secondEngine,
    this.now = DateTime.now,
    this.git = const GitProgram(),
    this.fullReport,
  }) : _engines = BothEngines(rules: rules, secondEngine: secondEngine);

  /// The name of the command a result of the gate names.
  static const command = 'gate';

  /// The rules of assay the gate judges with.
  final RuleRegistry rules;

  final BothEngines _engines;

  /// The moment the gate takes for now.
  final DateTime Function() now;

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

  /// The judgement at turn end: judges the changed files of [session] in
  /// [project] with both engines.
  ///
  /// The steps are those of the turn-end judgement. The configuration is
  /// loaded, and when it is in error the gate fails with the error as its
  /// message and judges nothing. The changed files are found, and of them
  /// the Dart files of the project that the configuration does not exclude
  /// are kept. The two engines run on those and what they found is merged.
  /// A changed Dart file that should be among them and is not is never
  /// left out: it is not judged, and fails the gate with the reason.
  /// The new suppressions are found, by comparing the changed files with
  /// their before-state. The baseline is checked for growth. The
  /// cross-file checks run on the whole project where the change holds a
  /// file they read (see [ChangeUnderJudgement]), and their results pass
  /// through the baseline and past the cross-file mark of the session, which
  /// takes out of the message those that stood when the session was first
  /// observed: they and the files the change did not touch that do not
  /// compile are whole-project results, which fail nothing. Then the
  /// gate decides and writes the full report. With no changed file to
  /// judge neither engine is run, and the gate passes unless the baseline
  /// grew.
  ///
  /// The baseline does not apply to a changed file: a blocking
  /// violation in one fails the gate also when the baseline knows it, and
  /// is marked as such. What the change added to the baseline fails the
  /// gate, whichever way the entries got there: every entry the baseline
  /// holds now and did not hold before the change. Before is the baseline
  /// file at the session base where the changed files come from git, and
  /// the baseline mark of the session where they come from the session
  /// ledger. An entry that this run removes because it no longer matches
  /// is not one the baseline holds now, and removing entries is never
  /// growth. Where the baseline before the change cannot be read, it is
  /// not known what was added, and no entry counts as added; the run says
  /// so among its notes.
  ///
  /// The changes the change made to the configuration are found as well:
  /// the configuration now against the one before the change, which is
  /// read from the options files at the session base where the changed
  /// files come from git, and from the configuration mark of the session
  /// where they come from the session ledger. They are listed and fail
  /// nothing. A configuration that is in error fails the gate as a
  /// configuration error, and is compared with nothing: its changes are
  /// listed once it is valid again. Where the session has no configuration
  /// mark there is nothing to compare with, and none is listed. Neither is
  /// one where the root options file was there before the change and could
  /// not be read: it is then not known what the change did to the
  /// configuration, and the run says so among its notes.
  ///
  /// [session] is the identifier of the session whose change is judged.
  /// Without one it is the most recently observed session of the project.
  ///
  /// [since] says what the change is the change since, in place of a
  /// session: a mark of the project or a commit, see [ChangeSince]. No
  /// session is then read or observed, and the cross-file results that
  /// stood are those of [since]. It is an [ArgumentError] to give it with
  /// a [session] or with [toAgent].
  ///
  /// [toAgent] says that the run is the turn-end hook of the agent of the
  /// session, which is handed the message of this run. Only then is the
  /// session observed here as by the other hooks, so that a session the
  /// gate sees first is first observed now, with its cross-file mark taken
  /// by a pass of its own before the judgement; and only then is the session's
  /// record of what was delivered brought up to date, by the
  /// [GateRun.recordAnswered] of the run, which the hook calls once its
  /// answer is written. Only then, too, does
  /// the run say what the person is to be told, each thing once in a
  /// session: that the session was not observed from its start, so that
  /// what it committed before its session base is not judged, and how
  /// often the hook after an edit failed in it.
  ///
  /// Only then, too, is the agent blocked once in a state. A run that
  /// fails has the state it fails in stored, a `BlockedState`: the change
  /// under judgement and everything that made the gate fail. A run that
  /// fails in the state the session holds from its last block is
  /// [GateRun.released]: the agent has changed nothing since it was told
  /// what fails, so it is let go, and the person is told that the gate
  /// still fails, at every such turn end. That is decided after the
  /// judgement and never in its place, and by nothing but the state: a run
  /// that passes forgets the state, and a run that cannot say what the
  /// change holds has none to compare, and blocks.
  ///
  /// A run that
  /// a person starts by hand writes nothing to the per-session store. It
  /// judges a session that was observed, and starts none; it reads the
  /// record and leaves it as it is: it shows what the agent would be told
  /// and tells the agent nothing, so the next gate run at turn end still
  /// hands over what is new. It releases nobody, and fails as often as it
  /// is run.
  ///
  /// Throws a [NoChangeToJudge] when nothing says what the change is, and
  /// an [UnknownSession] when a run by hand is given a [session] that was
  /// never observed.
  Future<GateRun> judgeChanges(
    Project project, {
    String? session,
    bool toAgent = false,
    ChangeSince? since,
  }) async {
    if (since != null && (session != null || toAgent)) {
      throw ArgumentError.value(since, 'since', 'Not with a session.');
    }
    final run = OpenGateRun(project, fullReport: fullReport);
    final judgedSession = since != null
        ? null
        : await ObservedSession.judgedIn(
            project,
            session,
            toAgent: toAgent,
            means: () => ObservedSession.meansAtTurnEnd(
              project,
              rules,
              now: now,
              git: git,
            ),
          );
    ChangedFilesOrigin originUnder(Configuration configuration) =>
        since?.originIn(project, git: git, configuration: configuration) ??
        _originOf(project, judgedSession, configuration);
    final judged = await _judgedChange(run, originUnder);
    final decided = _decided(run, judged, (
      session: judgedSession,
      since: since,
    ), origin: () => originUnder(judged.configuration));
    if (!toAgent || judgedSession == null) return decided;
    return answeredAtTurnEnd(project, judgedSession, decided);
  }

  /// Judges the change for the run [run] with both engines, against the
  /// baseline, with its changed files from where [originUnder] says under
  /// a configuration: everything the judgement at turn end finds before it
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

  /// Decides the gate for [judged], the change of the session or the change
  /// since what [of] names, as the run [run] judged it, and writes the full
  /// report. [origin] gives where the changed files come from now, for the
  /// record of the change, where the paths have to be asked for again.
  GateRun _decided(
    OpenGateRun run,
    JudgedChange judged,
    ({ObservedSession? session, ChangeSince? since}) of, {
    required ChangedFilesOrigin Function() origin,
  }) {
    final (:session, :since) = of;
    final project = run.project;
    final changes = judged.changes;
    final changedFiles = {...?changes?.judged, ...?changes?.couldNotBeJudged};
    final state = session == null
        ? null
        : SessionStore(project.root).read(session.id);
    final input = GateInput(
      scope: ResultScope.changed,
      analysis: judged.analysis,
      reportPath: run.reportPathOr(
        GateReports.pathOf(scope: ResultScope.changed, session: session?.id),
      ),
      changedFiles: changedFiles,
      newSuppressions: judged.newSuppressions,
      packagesNotFetched: run.packagesNotFetched(judged.configuration),
      configurationChanges: judged.configurationChanges,
      baseline: judged.consulted?.forTheDecision,
      wholeProject: judged.engines.wholeProject?.resultsBeside(changedFiles),
      delivered: state == null ? null : DeliveredRecord.of(state),
      standing:
          since?.standing ?? (state == null ? null : CrossFileMark.of(state)),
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

  /// Where the changed files of [session] in [project] come from, under
  /// [configuration], with the git of this gate.
  ChangedFilesOrigin _originOf(
    Project project,
    ObservedSession? session,
    Configuration configuration,
  ) => changedFilesOriginOf(
    project,
    session,
    git: git,
    configuration: configuration,
  );
}
