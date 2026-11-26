import 'dart:io';

/// The kinds of answer at turn end, as an agent adapter gives each its
/// form in the protocol of its agent.
enum TurnEndKind {
  /// The gate fails, or the change of the session holds a new
  /// suppression: the agent is held, and handed the message.
  block,

  /// The gate passes with something new: the message is handed over once,
  /// and the agent stops. An agent that cannot be handed it without being
  /// held is handed nothing, and the person is shown it.
  passWithNews,

  /// The gate passes with nothing new: the agent stops, handed nothing.
  silentPass,

  /// The turn end blocks in the state the agent was last blocked in, or
  /// with no state to compare after as many such blocks in a row as the
  /// agent allows: the agent is released, and the person is told that the
  /// gate still fails.
  stillFailing,

  /// The gate could not run: nothing was judged, the agent is not held and
  /// is handed nothing, and the person is told why where it is to be told.
  couldNotRun,

  /// The plugin was asked to end while the gate ran: it answers nothing,
  /// and ends.
  ended,
}

/// What the turn end answers the agent of a session, and tells its person.
final class TurnEndAnswer {
  /// Creates the answer of [kind], with [toAgent] as the message to hand
  /// over and [toPerson] as what the person is told, and with [record] as
  /// what [recordAnswered] does.
  TurnEndAnswer(
    this.kind, {
    this.toAgent,
    List<String> toPerson = const [],
    List<String> warnings = const [],
    this.endedBy,
    void Function()? record,
  }) : toPerson = List.unmodifiable(toPerson),
       warnings = List.unmodifiable(warnings),
       _record = record;

  /// The kind of the answer.
  final TurnEndKind kind;

  /// The message of the gate to hand to the agent: for a block, and for a
  /// pass with something new where the agent can be handed it; `null` for
  /// every other answer.
  final String? toAgent;

  /// What the person is told and the agent is not, each a notice of a few
  /// lines; empty where there is nothing to tell that was not told before.
  /// Where the agent is released from a gate that still fails, the first
  /// of them says so, and where the news of a gate that passes is not
  /// handed to the agent, the first of them is the news.
  final List<String> toPerson;

  /// What assay warned of in the run, each one line for the person: a
  /// warning changes no answer.
  final List<String> warnings;

  /// The signal that ended the run, for an answer of [TurnEndKind.ended]:
  /// the plugin ends with the exit code of a program that the signal
  /// ended.
  final ProcessSignal? endedBy;

  final void Function()? _record;

  /// Records in the per-session store that the agent of the session was
  /// answered with this answer: what was delivered to it, what the person
  /// was told, and the state it was blocked in, or that it was not
  /// blocked.
  ///
  /// The agent adapter calls it once its answer is out, and never before.
  /// An answer that did not get out, because the hook was ended first,
  /// then leaves the store as it was, and the next turn end answers the
  /// same again; a state that was stored first would release an agent
  /// that was never told what fails.
  void recordAnswered() => _record?.call();

  @override
  String toString() => 'TurnEndAnswer(${kind.name})';
}
