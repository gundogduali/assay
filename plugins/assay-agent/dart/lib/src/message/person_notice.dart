/// What the gate tells the person, and not the agent, when it runs as the
/// turn-end hook of an agent: plain text, a few lines, in the form of the
/// message of the gate. An agent adapter shows it through whatever its
/// agent has for a message that the person reads and the agent is not
/// handed.
library;

import 'package:assay_agent/src/assay_program/assay_location.dart';
import 'package:assay_agent/src/message/gate_message.dart';
import 'package:assay_agent/src/paths.dart';
import 'package:assay_agent/src/printable.dart';
import 'package:assay_agent/src/session/hook_log.dart';
import 'package:assay_agent/src/session/session_observation.dart';

/// The most characters a notice has. It is short, and far below the 10,000
/// characters at which an agent may cut a message for the person down to a
/// preview.
const personNoticeBudget = 1500;

const _couldNotRunHead = 'assay gate: COULD NOT RUN - ';

const _notJudged = 'The change of this turn was not judged.';

/// What is left of a reason that was cut.
const _cut = ' ...';

/// The notice of a gate that could not run at turn end, for [reason].
///
/// Its first line says that the gate could not run, and why: [reason] in
/// one line, whatever it holds, cut where it is too long for the notice to
/// stay within [personNoticeBudget]. Its second line says that the change
/// of the turn was not judged: "could not run" is no verdict, and the
/// agent was let go. Its third line says what the person can do, which is
/// [next], the end of a sentence that starts with "Next:"; there is none
/// where nothing is known to do.
String couldNotRunNotice(String reason, {String? next}) => _noticeOf(
  _couldNotRunHead,
  reason,
  [_notJudged, if (next != null) 'Next: $next'].join('\n'),
);

/// The notice that starts with [head] and [reason] in one line, whatever
/// it holds, cut where it is too long for the notice to stay within
/// [personNoticeBudget], with the lines of [rest] after it.
String _noticeOf(String head, String reason, String rest) {
  final room = personNoticeBudget - head.length - 1 - rest.length;
  final oneLine = printable(reason.trim().replaceAll(RegExp(r'\s+'), ' '));
  final said = oneLine.length <= room
      ? oneLine
      : '${oneLine.substring(0, room - _cut.length).trimRight()}$_cut';
  return '$head$said\n$rest';
}

/// The notice of a gate that judged the change but could not write all it
/// writes, as a baseline file or the full report, for [reason]: the
/// answer is the one of its verdict all the same, and the person is told
/// what was not written.
String notWrittenNotice(String reason) => _noticeOf(
  'assay gate: judged, but not all of it was written - ',
  reason,
  'The agent was answered by the verdict of the gate all the same.',
);

/// The notice that the mark of the session could not be used, for
/// [reason], as where it was taken by a version of assay whose mark the
/// one installed now does not read, or was removed: a new mark was taken
/// at this turn end, once in a session, and the change since it is what
/// later turn ends judge.
String markTakenAgainNotice(String reason) => _noticeOf(
  'assay gate: the mark of this session could not be used - ',
  reason,
  'A new mark was taken now, so what the session changed before this turn '
      'end was not judged; the next turn ends judge the change since it.',
);

/// The notice of a gate that still fails, with [message], in the state the
/// agent was last blocked in: the agent was released, and this is what the
/// person is shown in place of a block.
///
/// Its first line says that the gate still fails, with the counts of the
/// first line of the message of the gate. Its second line says why the
/// agent was let go: it stopped without changing anything since it was
/// last told what fails, so telling it again would change nothing. Its
/// third line names the full report, at [reportPath], which holds what
/// fails; the message itself was given to the agent and is not said again.
String stillFailingNotice(GateMessage message, String reportPath) =>
    'assay gate: STILL FAILING - ${message.counts}\n'
    'The agent stopped without changing anything since it was last told '
    'what fails, and was not held again.\n'
    'Full report: $reportPath';

/// The notice of a gate that still fails, with [message], where the agent
/// was held at [heldInARow] turn ends in a row with no state of the change
/// to compare with the last one, which is as many as its agent allows: the
/// gate did not say what the change holds, as where a changed file could
/// not be read, so the turn end could not tell whether the agent changed
/// anything since it was told what fails. The agent was released, and this
/// is what the person is shown in place of a block.
///
/// It is in the form of [stillFailingNotice]: the counts of the first line
/// of the message of the gate, why the agent was let go, and the full
/// report, at [reportPath].
String stillFailingUncomparedNotice(
  GateMessage message,
  String reportPath, {
  required int heldInARow,
}) =>
    'assay gate: STILL FAILING - ${message.counts}\n'
    'The agent was held at $heldInARow turn ends in a row whose change '
    'could not be compared with the last one, as the gate did not say what '
    'the change holds, and was not held again.\n'
    'Full report: $reportPath';

/// The notice of a gate that passes with something new, with [message], at
/// the turn end of an agent that cannot be handed it without being held:
/// the person is shown what the agent would have been handed, and the agent
/// stops.
///
/// It is the text of [message] where that is within [personNoticeBudget],
/// which ends with the line that names the full report. Where it is longer,
/// it is cut at the end of a line, " ..." after the last line it keeps,
/// and the line that names the full report, at [reportPath], ends it as it
/// ends the message.
String newsNotice(GateMessage message, String reportPath) {
  final text = message.text;
  if (text.length <= personNoticeBudget) return text;
  final end = '$_cut\n\nFull report: $reportPath';
  final room = personNoticeBudget - end.length;
  var kept = '';
  for (final line in text.split('\n')) {
    final longer = kept.isEmpty ? line : '$kept\n$line';
    if (longer.trimRight().length > room) break;
    kept = longer;
  }
  return '${kept.trimRight()}$end';
}

/// The notice of a session that was not observed from its start, whose
/// first observation is [observation]: its session base can be later than
/// the start of the session, and what the session committed before it is
/// not part of the change the gate judges.
///
/// Its first line says when the session was first seen, by which hook
/// where the per-session store says so, and that commits made earlier in
/// the session were not judged. Where the hook after an edit failed
/// [afterEditFailures] times in the session before that, a line says so
/// and where the log says why: a failure there is what left the session
/// unseen. Its last line says how to avoid it with what a user of the
/// agent plugin can do, which wires its hooks itself: have the plugin
/// enabled and assay installed before a session starts, keep the state of
/// the plugin, and read why a hook at session start failed in the log of
/// the hooks. The gate judges all the same, against the session base it
/// has.
String firstSeenLateNotice(
  SessionObservation observation, {
  int afterEditFailures = 0,
}) {
  // The date and the time of day to the second, as a person reads them:
  // what stands before and after the `T`, without the parts of a second.
  final [day, time] = observation.firstObserved.toUtc().toIso8601String().split(
    'T',
  );
  final moment = '$day ${time.split('.').first} UTC';
  final by = switch (observation.firstObservedBy) {
    SessionObserver.turnEnd => ', by the turn-end hook',
    SessionObserver.afterEdit => ', by the hook after an edit',
    SessionObserver.sessionContinued =>
      ', by the session-start hook when the session was continued',
    SessionObserver.sessionStart || null => '',
  };
  // The directory that holds the per-session store, and all else the
  // agent plugin keeps for a project.
  const keepTheStore = 'do not remove `$stateDirectory` during a session';
  final avoid = observation.firstObservedBy == SessionObserver.sessionContinued
      ? 'To avoid this, $keepTheStore.'
      : 'To avoid this, enable the agent plugin and install assay before a '
            'session starts, and $keepTheStore; a hook at session start that '
            'failed says why in `${HookLog.path}`.';
  final failed = afterEditFailures == 0
      ? ''
      : 'Before that, the hook after an edit failed '
            '${_times(afterEditFailures)} in this session; `${HookLog.path}` '
            'says why.\n';
  return 'assay gate: this session was first seen at $moment$by, so commits '
      'made earlier in this session were not judged.\n$failed$avoid';
}

/// [count] as a number of times: `1 time`, `2 times`.
String _times(int count) => '$count ${count == 1 ? 'time' : 'times'}';

/// The notice that the hook after an edit failed [failures] times since
/// the session was first seen, in one line that names its log. The hook
/// itself never says so: it prints nothing and lets the agent go on.
String afterEditFailuresNotice(int failures) =>
    'assay gate: the hook after an edit failed ${_times(failures)} since '
    'this session was first seen; see `${HookLog.path}`.';

/// The notice of a gate that could not run at turn end because the
/// program assay could not be started, for [reason]: a notice that could
/// not run, which says what to do, with the place of [setting] as where
/// the command that runs assay is set, and that it is said once in a
/// session.
String assayMissingNotice(String reason, {required AssaySetting setting}) =>
    couldNotRunNotice(
      reason,
      next:
          'install assay, or set the command that runs it in '
          '${setting.place}. This is said once in a session; the agent is '
          'not held while assay is missing.',
    );

/// The notice of a gate that could not run at turn end because the
/// program assay does not write the result schema the plugin reads, for
/// [reason]: a notice that could not run, which says what to do, with the
/// place of [setting] as where the command that runs assay is set, and
/// that it is said once in a session.
String assayUnusableNotice(String reason, {required AssaySetting setting}) =>
    couldNotRunNotice(
      reason,
      next:
          'install a version of assay that writes it, or set the command '
          'that runs one in ${setting.place}. This is said once in a '
          'session; the agent is not held while assay cannot be used.',
    );
