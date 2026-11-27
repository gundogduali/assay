import 'package:assay_agent/src/agent/agent_adapter.dart';
import 'package:assay_agent/src/assay_program/assay_location.dart';
import 'package:assay_agent/src/assay_program/assay_run.dart';
import 'package:assay_agent/src/assay_program/assay_version.dart';
import 'package:assay_agent/src/ledger/file_touch.dart';
import 'package:assay_agent/src/ledger/ledger_record.dart';
import 'package:assay_agent/src/message/person_notice.dart';
import 'package:assay_agent/src/session/hook_log.dart';
import 'package:assay_agent/src/session/housekeeping.dart';
import 'package:assay_agent/src/session/project_marker.dart';
import 'package:assay_agent/src/session/session_observation.dart';
import 'package:assay_agent/src/turn_end/assay_gate.dart';
import 'package:assay_agent/src/turn_end/gate_program.dart';
import 'package:assay_agent/src/turn_end/told_record.dart';
import 'package:assay_agent/src/turn_end/turn_end.dart';
import 'package:assay_agent/src/turn_end/turn_end_answer.dart';

/// What a hook did: its answer, and what is recorded once the answer is
/// out.
final class HookOutcome {
  /// Creates the outcome with [answer], and with [recordAnswered] as what
  /// is recorded once it is out.
  const HookOutcome(this.answer, {this.recordAnswered = _nothing});

  /// The answer of a hook that writes nothing and lets the agent go on.
  static const nothing = HookOutcome(.nothing);

  /// What the hook writes, and its exit code.
  final HookAnswer answer;

  /// Records in the per-session store what the session was answered. It
  /// is called once [answer] is out, and never where it did not get out.
  final void Function() recordAnswered;

  static void _nothing() {}
}

/// The means with which the hooks reach the program assay: they find it,
/// check it once in a session, and run it as the marker and the gate.
/// It is the seam at which the tests run the hooks without the program.
final class AssayMeans {
  /// Creates the means; each is the real one unless given.
  const AssayMeans({
    this.find = findAssay,
    this.check = checkAssay,
    this.marker = AssayMarker.new,
    this.gate = AssayGate.new,
  });

  /// Finds the program, with the setting that names it.
  final AssayLocation Function(AssaySetting setting) find;

  /// Says whether the program that a command runs can be used.
  final Future<AssayCheck> Function(List<String> command) check;

  /// The marker that a command runs.
  final ProjectMarker Function(List<String> command) marker;

  /// The gate that a command runs.
  final GateProgram Function(List<String> command) gate;
}

/// The three hooks of an AI coding agent in the project at [projectRoot],
/// each given the input of the agent's hook, which [adapter] reads, and
/// answering as [adapter] says.
///
/// The hook at session start and the hook after an edit answer nothing
/// and always let the agent go on: a failure of their own goes to the
/// [HookLog]. Where the program assay is not found or cannot be used,
/// they do nothing, and the hook at turn end tells the person once in the
/// session. The hook at turn end never ends with an exit code that blocks
/// the agent by itself: a failure of its own is a gate that could not
/// run.
final class AgentHooks {
  /// Creates the hooks of the project at [projectRoot].
  AgentHooks({
    required this.projectRoot,
    required this.adapter,
    this.assay = const AssayMeans(),
    this.now = DateTime.now,
  });

  /// The directory of the project.
  final String projectRoot;

  /// The agent adapter of the agent whose hooks these are.
  final AgentAdapter adapter;

  /// The means with which the program assay is reached.
  final AssayMeans assay;

  /// Gives the time.
  final DateTime Function() now;

  /// The hook at session start: it observes the session that [input]
  /// names, which takes its mark with the whole-project results that
  /// stand where the session is not observed yet, and keeps house
  /// among the sessions of the project. A session the per-session store
  /// holds is left as it is, which is how a session that is resumed keeps
  /// its mark.
  Future<HookOutcome> sessionStart(String input) async {
    String? session;
    try {
      final start = adapter.readSessionStart(input);
      session = start.session;
      if (await _usable(start.session, HookLog.sessionStart)
          case final usable?) {
        await observeSession(
          projectRoot: projectRoot,
          session: start.session,
          by: start.opens
              ? SessionObserver.sessionStart
              : SessionObserver.sessionContinued,
          means: _means(usable),
        );
      }
      keepHouse(projectRoot: projectRoot, current: start.session, now: now());
    } on Object catch (error) {
      // Whatever fails here fails the hook alone, never the session.
      _log(HookLog.sessionStart, error, session: session);
    }
    return HookOutcome.nothing;
  }

  /// The hook after an edit: it records in the session ledger each touch
  /// of a file that [input] tells of, in order, once the session is
  /// observed. Only the first touch of a file in the session is recorded,
  /// so a file that one edit touches twice keeps what it was before the
  /// first. A tool that writes no file and a file outside the project are
  /// not recorded.
  ///
  /// A failure is logged with the session where [input] named it, so that
  /// the turn end that sees the session first can tell the person of a
  /// failure that left it unseen.
  Future<HookOutcome> afterEdit(String input) async {
    String? session;
    try {
      final touches = adapter.readFileTouches(input);
      if (touches.isEmpty) return HookOutcome.nothing;
      session = touches.first.session;
      if (await _usable(session, HookLog.afterEdit) case final usable?) {
        await _recordEach(touches, _means(usable));
      }
    } on Object catch (error) {
      // Whatever fails here fails the hook alone, never the agent's edit.
      _log(HookLog.afterEdit, error, session: session);
    }
    return HookOutcome.nothing;
  }

  /// Records each of [touches] in order, with [means]. A touch whose
  /// record fails is logged, and the others are still recorded; but where
  /// no mark of the session can be taken, none can be recorded, and the
  /// mark is not tried again for each file.
  Future<void> _recordEach(
    List<FileTouch> touches,
    ObservationMeans means,
  ) async {
    for (final touch in touches) {
      try {
        await recordFileTouch(
          projectRoot: projectRoot,
          touch: touch,
          means: means,
        );
      } on MarkFailure {
        rethrow;
      } on Object catch (error) {
        _log(HookLog.afterEdit, error, session: touch.session);
      }
    }
  }

  /// The hook at turn end: the gate judges the change of the session that
  /// [input] names, as [TurnEnd] says, by what [adapter] says the agent
  /// can be answered with, and the agent is answered as [adapter] gives the
  /// answer its form.
  Future<HookOutcome> turnEnd(String input) async {
    final EndingTurn turn;
    try {
      turn = adapter.readTurnEnd(input);
    } on FormatException catch (exception) {
      return _couldNotRun(
        '${exception.message}.',
        next:
            'check how the turn-end hook of the agent plugin is wired: it '
            'reads the hook input of the turn end from standard input.',
      );
    }
    try {
      final answer = await _turnEndAnswer(turn);
      return HookOutcome(
        adapter.answerTo(answer),
        recordAnswered: answer.recordAnswered,
      );
    } on AssayRunEnded catch (ended) {
      return HookOutcome(
        adapter.answerTo(
          TurnEndAnswer(TurnEndKind.ended, endedBy: ended.signal),
        ),
      );
    } on Object catch (error) {
      return _couldNotRun('$error');
    }
  }

  Future<TurnEndAnswer> _turnEndAnswer(EndingTurn turn) async {
    final session = turn.session;
    TurnEndAnswer without(String notice) => turnEndWithoutAssay(
      projectRoot: projectRoot,
      session: session,
      notice: notice,
    );
    final setting = adapter.assaySetting;
    final List<String> command;
    switch (assay.find(setting)) {
      case AssayNotFound(:final reason):
        return without(assayMissingNotice(reason, setting: setting));
      case FoundAssay(command: final found):
        command = found;
    }
    return switch (await checkAssayOnce(
      projectRoot: projectRoot,
      session: session,
      command: command,
      check: assay.check,
    )) {
      UsableAssay() => TurnEnd(
        projectRoot: projectRoot,
        marker: assay.marker(command),
        gate: assay.gate(command),
        setting: setting,
        capabilities: adapter.capabilities,
        now: now,
      ).answer(session, continued: turn.continued),
      UnusableAssay(:final reason) => without(
        assayUnusableNotice(reason, setting: setting),
      ),
      AssayNotStartable(:final reason) => without(
        assayMissingNotice(reason, setting: setting),
      ),
    };
  }

  /// The command that runs the program assay for [session], where it is
  /// found and can be used; `null` where it cannot, which the turn end
  /// tells the person of. A program that was found and could not be
  /// started is a failure of the hook named [hook] as well, and is logged:
  /// the turn end tells only of one that it cannot start itself.
  Future<List<String>?> _usable(String session, String hook) async {
    if (assay.find(adapter.assaySetting) case FoundAssay(:final command)) {
      final checked = await checkAssayOnce(
        projectRoot: projectRoot,
        session: session,
        command: command,
        check: assay.check,
      );
      if (checked is UsableAssay) return command;
      if (checked case AssayNotStartable(:final reason)) {
        _log(hook, reason, session: session);
      }
    }
    return null;
  }

  ObservationMeans _means(List<String> command) => ObservationMeans(
    marker: assay.marker(command),
    crossFile: true,
    now: now,
  );

  HookOutcome _couldNotRun(String reason, {String? next}) => HookOutcome(
    adapter.answerTo(
      TurnEndAnswer(
        TurnEndKind.couldNotRun,
        toPerson: [couldNotRunNotice(reason, next: next)],
      ),
    ),
  );

  void _log(String hook, Object error, {String? session}) =>
      HookLog(projectRoot, now: now).add(hook, switch (error) {
        FormatException(:final message) => message,
        _ => '$error',
      }, session: session);
}
