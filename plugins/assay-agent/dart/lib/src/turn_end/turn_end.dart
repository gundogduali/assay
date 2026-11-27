import 'package:assay_agent/src/agent/agent_adapter.dart';
import 'package:assay_agent/src/assay_program/assay_location.dart';
import 'package:assay_agent/src/ledger/session_ledger.dart';
import 'package:assay_agent/src/message/delivered_record.dart';
import 'package:assay_agent/src/message/gate_message.dart';
import 'package:assay_agent/src/message/person_notice.dart';
import 'package:assay_agent/src/result/gate_result.dart';
import 'package:assay_agent/src/result/json_fields.dart';
import 'package:assay_agent/src/session/hook_log.dart';
import 'package:assay_agent/src/session/observed_session.dart';
import 'package:assay_agent/src/session/project_marker.dart';
import 'package:assay_agent/src/session/session_observation.dart';
import 'package:assay_agent/src/session/session_reports.dart';
import 'package:assay_agent/src/session/session_store.dart';
import 'package:assay_agent/src/turn_end/blocked_state.dart';
import 'package:assay_agent/src/turn_end/gate_program.dart';
import 'package:assay_agent/src/turn_end/ledger_changes.dart';
import 'package:assay_agent/src/turn_end/told_record.dart';
import 'package:assay_agent/src/turn_end/turn_end_answer.dart';

/// The turn end of a session of an AI coding agent in a project, whatever
/// the agent: the gate judges the change of the session since its mark,
/// and the answer says whether the agent is held, what it is handed and
/// what the person is told.
///
/// The session is observed here as the other hooks observe it, so a
/// session that the turn end sees first has its mark taken now, with the
/// whole-project results that stand, of the cross-file and the
/// project-file checks. The gate is then run on
/// the change since that mark: from git, and where the mark was taken in
/// no repository with the list of changes that the session ledger gives.
/// It writes the full report under `.dart_tool/assay_agent/reports/`, and
/// its JSON result is what the answer is made of.
///
/// The gate judges at every turn end, and the agent is blocked where it
/// fails, and also where the change of the session holds a new
/// suppression, justified or not, whatever the options of the project say,
/// or a new coverage-ignore comment, although the gate never judges
/// coverage at turn end: an agent that is told what fails is not to hide
/// it, from the rules or from a coverage condition in continuous
/// integration. The verdict of the gate stays what the gate said, so a run
/// in continuous integration is not held by a suppression with a
/// justification or by a coverage-ignore comment. One that stood before
/// the session is not new, as the gate tells which are new. One that the
/// person wrote during the session cannot be told apart from one the agent
/// wrote: the agent is told to say so to the person and to leave it, and
/// the next turn end in that state releases the agent as for any state it
/// was blocked in, with the notice to the person.
///
/// It blocks an agent once in a state: a gate that fails in the state the
/// agent was last blocked in releases it, and the person is told that the
/// gate still fails; unless no turn end of the turn the block continued
/// followed it, where the agent says so. Where there is no state to
/// compare it blocks every time, unless the agent allows only so many such
/// blocks in a row (see [AgentHold]). A gate that passes hands over only what was not delivered
/// before in the session, and nothing where nothing is new; to an agent
/// that cannot be handed it without being held it hands nothing, and the
/// person is shown it instead. A gate that could not run releases the
/// agent and tells the person why; that the program assay cannot be
/// started is told once in a session. A mark of the session that assay
/// cannot use, as one an earlier version took, is taken again once in the
/// session, and the person is told that the change so far was not judged.
final class TurnEnd {
  /// Creates the turn end of the project at the directory [projectRoot],
  /// with [marker] taking the mark of a session seen first, [gate] running
  /// the gate, [setting] as the setting that names the program assay,
  /// [capabilities] as what the agent can be answered with, and [now] as
  /// its clock.
  TurnEnd({
    required this.projectRoot,
    required this.marker,
    required this.gate,
    required this.setting,
    required this.capabilities,
    this.now = DateTime.now,
  });

  /// The directory of the project.
  final String projectRoot;

  /// What takes the mark of the project for a session seen first.
  final ProjectMarker marker;

  /// What runs the gate.
  final GateProgram gate;

  /// The setting in which the person names the command that runs the
  /// program assay, as the agent hands it to the hooks: the notice that
  /// assay could not be started says where it is set.
  final AssaySetting setting;

  /// What the agent can be answered with at turn end, as its adapter
  /// declares it.
  final AgentCapabilities capabilities;

  /// Gives the time.
  final DateTime Function() now;

  /// The answer to the turn end of the session [session], by the
  /// identifier the agent gives it; [continued] says whether a block
  /// already continued the turn, where the agent says it (see
  /// [EndingTurn.continued]).
  ///
  /// Nothing is written to the per-session store here but the first
  /// observation of a session. What the session keeps of the answer is
  /// written by [TurnEndAnswer.recordAnswered], once the answer is out.
  Future<TurnEndAnswer> answer(String session, {bool? continued}) async {
    try {
      final observation = await observeSession(
        projectRoot: projectRoot,
        session: session,
        by: SessionObserver.turnEnd,
        means: ObservedSession.meansAtTurnEnd(marker, now: now),
      );
      return await _judged(ObservedSession(session, observation), continued);
    } on MarkFailure catch (failure) {
      if (failure.endedBy case final signal?) {
        return TurnEndAnswer(TurnEndKind.ended, endedBy: signal);
      }
      return failure.assayMissing
          ? answerWithoutAssay(
              session,
              assayMissingNotice(failure.message, setting: setting),
            )
          : _couldNotRun(failure.message);
    } on Object catch (error) {
      return _couldNotRun('$error');
    }
  }

  /// The answer to the turn end of [session], judged by the gate, in a
  /// turn that a block continued as [continued] says.
  Future<TurnEndAnswer> _judged(
    ObservedSession session,
    bool? continued,
  ) async {
    final mark = session.observation.mark;
    if (mark == null) {
      return _couldNotRun(
        'the per-session store holds no mark of the session '
        '`${session.id}`, so there is nothing to judge the change since',
      );
    }
    final outcome = await gate.judge(
      GateRequest(
        projectRoot: projectRoot,
        mark: mark.path,
        reportPath: SessionReports.pathOf(
          scope: 'changed',
          session: session.id,
        ),
        changes: takenInNoRepository(projectRoot, mark.path)
            ? ledgerChanges(
                SessionLedger.of(SessionStore(projectRoot).read(session.id)),
              )
            : null,
      ),
    );
    return switch (outcome) {
      AssayNotStarted(:final reason) => answerWithoutAssay(
        session.id,
        assayMissingNotice(reason, setting: setting),
      ),
      GateEnded(:final signal) => TurnEndAnswer(
        TurnEndKind.ended,
        endedBy: signal,
      ),
      GateFinished() => _answerTo(outcome, session, mark, continued),
    };
  }

  /// The answer to the turn end of [session] where the gate ran and ended
  /// as [finished] says, judging the change since [mark], in a turn that a
  /// block continued as [continued] says.
  ///
  /// A gate that wrote its result is answered by it, also where it ended
  /// as one that could not run because it could not write a baseline file
  /// or the full report afterwards: the result is written last, into a
  /// file of its own for the run, and says what was judged. The person is
  /// told what was not written, by the warnings of the result, or where it
  /// has none by what the gate said on standard error.
  Future<TurnEndAnswer> _answerTo(
    GateFinished finished,
    ObservedSession session,
    SessionMark mark,
    bool? continued,
  ) async {
    final said = finished.errors.trim();
    final exitCode = finished.exitCode;
    final text = finished.result;
    if (text == null) {
      if (_refusesTheMark(finished, mark)) {
        return _markTakenAgain(session.id, mark, said);
      }
      return _couldNotRun(
        said.isNotEmpty
            ? said
            : '`assay gate` ended with exit code $exitCode and wrote no '
                  'result',
        mark: mark.path,
      );
    }
    final GateResult result;
    try {
      result = GateResult.parse(text);
    } on ResultFormatException catch (exception) {
      return _couldNotRun(
        'the JSON result of `assay gate` cannot be read: ${exception.message}',
        mark: mark.path,
      );
    }
    final notWritten =
        exitCode == _couldNotRunExitCode &&
            result.warnings.isEmpty &&
            said.isNotEmpty
        ? notWrittenNotice(said)
        : null;
    return _decided(
      result,
      session,
      continued: continued,
      notWritten: notWritten,
    );
  }

  /// Whether [finished], a run of the gate that wrote no result, ended
  /// with the usage error of a mark that assay could not use: the one at
  /// [mark], which it names, where that mark was not taken again already.
  /// A version of assay installed during the session can refuse the mark
  /// that an earlier one took, and a mark file can be removed.
  static bool _refusesTheMark(GateFinished finished, SessionMark mark) =>
      finished.exitCode == _usageErrorExitCode &&
      !mark.takenAgain &&
      finished.errors.contains(mark.path.split('/').last);

  /// The answer where assay could not use the mark of [session] at
  /// [refused], for [reason]: the mark is taken again, once in a session,
  /// and the person is told that the change of the session so far was not
  /// judged. Where no mark can be taken, the gate could not run.
  Future<TurnEndAnswer> _markTakenAgain(
    String session,
    SessionMark refused,
    String reason,
  ) async {
    try {
      await takeMarkAgain(
        projectRoot: projectRoot,
        session: session,
        refused: refused,
        means: ObservedSession.meansAtTurnEnd(marker, now: now),
      );
    } on MarkFailure catch (failure) {
      if (failure.endedBy case final signal?) {
        return TurnEndAnswer(TurnEndKind.ended, endedBy: signal);
      }
      return _couldNotRun('$reason ${failure.message}', mark: refused.path);
    }
    return TurnEndAnswer(
      TurnEndKind.couldNotRun,
      toPerson: [markTakenAgainNotice(reason)],
    );
  }

  /// The answer to the turn end of [session] where the gate found
  /// [result], in a turn that a block continued as [continued] says;
  /// [notWritten] is what the person is told of what the gate could not
  /// write, where there is something.
  TurnEndAnswer _decided(
    GateResult result,
    ObservedSession session, {
    required bool? continued,
    String? notWritten,
  }) {
    final store = SessionStore(projectRoot);
    final kept = store.read(session.id);
    final observation = session.observation;
    final told = ToldRecord.of(kept);
    final failures = HookLog(
      projectRoot,
    ).failuresOf(HookLog.afterEdit, since: observation.firstObserved);
    final late = !observation.fromItsStart && !told.firstSeenLate;
    final (:message, :delivered) = composeGateMessage(
      result,
      DeliveredRecord.of(kept),
    );
    final hold = AgentHold.of(
      result,
      KeptHold.of(kept, continued: continued),
      blocks: message.blocks,
      bound: capabilities.blocksWithoutStateInARow,
    );
    final kind = _kindOf(message, released: hold.release != null);
    return TurnEndAnswer(
      kind,
      toAgent: _handsTheMessage(kind) ? message.text : null,
      toPerson: [
        ?_firstNotice(kind, hold, message, result.reportPath),
        if (late) _firstSeenLate(session),
        if (failures > told.afterEditFailures)
          afterEditFailuresNotice(failures),
        ?notWritten,
      ],
      warnings: result.warnings,
      record: () => store.update(
        session.id,
        (state) => ToldRecord(
          firstSeenLate: late,
          afterEditFailures: failures,
        ).storedIn(delivered.storedIn(hold.storedIn(state))),
      ),
    );
  }

  /// The notice that [session] was first seen late, with the failures of
  /// the hook after an edit in it before that: such a failure is what can
  /// have left it unseen, as one where no mark could be taken.
  String _firstSeenLate(ObservedSession session) => firstSeenLateNotice(
    session.observation,
    afterEditFailures: HookLog(projectRoot).failuresOf(
      HookLog.afterEdit,
      before: session.observation.firstObserved,
      session: session.id,
    ),
  );

  /// Whether the message of the gate is handed to the agent in an answer
  /// of [kind]: to a block, and to a pass with something new where the
  /// agent can be handed it.
  bool _handsTheMessage(TurnEndKind kind) => switch (kind) {
    TurnEndKind.block => true,
    TurnEndKind.passWithNews => capabilities.handsNewsToAgent,
    _ => false,
  };

  /// What the person is told first in an answer of [kind] with [message],
  /// where [hold] is how the agent was held and [reportPath] the path of
  /// the full report: that the gate still fails, where the agent is
  /// released, and the news, where the agent is not handed it.
  String? _firstNotice(
    TurnEndKind kind,
    AgentHold hold,
    GateMessage message,
    String reportPath,
  ) => switch (hold.release) {
    Release.sameState => stillFailingNotice(message, reportPath),
    Release.noStateInARow => stillFailingUncomparedNotice(
      message,
      reportPath,
      heldInARow: hold.withoutStateInARow,
    ),
    null when kind == .passWithNews && !capabilities.handsNewsToAgent =>
      newsNotice(message, reportPath),
    null => null,
  };

  /// The exit code of `assay gate` where it could not run.
  static const _couldNotRunExitCode = 3;

  /// The exit code of `assay gate` on a usage error, which writes no
  /// result.
  static const _usageErrorExitCode = 2;

  static TurnEndKind _kindOf(GateMessage message, {required bool released}) {
    if (released) return TurnEndKind.stillFailing;
    if (message.blocks) return TurnEndKind.block;
    return message.deliver ? TurnEndKind.passWithNews : TurnEndKind.silentPass;
  }

  /// The answer where the gate could not run, for [reason]; [mark] is the
  /// mark the change was to be judged since, where there is one.
  TurnEndAnswer _couldNotRun(String reason, {String? mark}) => TurnEndAnswer(
    TurnEndKind.couldNotRun,
    toPerson: [
      couldNotRunNotice(
        reason,
        next: mark == null
            ? null
            : 'run `assay gate --scope changed --since $mark` in the project '
                  'to judge the change by hand.',
      ),
    ],
  );

  /// The answer where the program assay cannot be used, as [notice]
  /// tells the person: see [turnEndWithoutAssay].
  TurnEndAnswer answerWithoutAssay(String session, String notice) =>
      turnEndWithoutAssay(
        projectRoot: projectRoot,
        session: session,
        notice: notice,
      );
}
