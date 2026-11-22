/// What the gate tells the person, and not the agent, when it runs as the
/// turn-end hook of an agent: plain text, a few lines, in the form of the
/// message of the gate. An agent adapter shows it through whatever its
/// agent has for a message that the person reads and the agent is not
/// handed.
library;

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
String couldNotRunNotice(String reason, {String? next}) {
  final rest = [_notJudged, if (next != null) 'Next: $next'].join('\n');
  final room = personNoticeBudget - _couldNotRunHead.length - 1 - rest.length;
  final oneLine = reason.trim().replaceAll(RegExp(r'\s+'), ' ');
  final said = oneLine.length <= room
      ? oneLine
      : '${oneLine.substring(0, room - _cut.length).trimRight()}$_cut';
  return '$_couldNotRunHead$said\n$rest';
}
