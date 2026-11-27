/// The answer of the turn-end hook of the agent plugin, read as the agent
/// whose session is played reads it, and the matchers of the answers the
/// tests expect.
library;

import 'dart:convert';
import 'dart:io';

import 'package:assay_agent/assay_agent.dart';
import 'package:test/test.dart';

import 'activated_assay.dart';
import 'files.dart';

/// What the agent does after the turn-end hook answered.
enum Agent {
  /// It is kept from stopping, and reads the message of the gate as the
  /// reason.
  blocked,

  /// It reads the message of the gate as additional context and goes on
  /// for one round. Claude Code's agent alone is handed news: Codex shows
  /// it to the person.
  handedNews,

  /// It stops, and was handed nothing.
  stops,
}

/// What the answer of the turn-end hook says, as an agent reads it: what
/// the agent does, the message of the gate it is given, and what the
/// person is shown.
typedef SaidAtTurnEnd = ({Agent agent, String? message, String? toPerson});

/// The answer of the turn-end hook, read as the agent reads it.
final class TurnEndAnswer {
  /// Reads [run], a run of the turn-end hook that took [took], in the
  /// project at [root], whose standard output [said] reads as the agent
  /// reads it.
  ///
  /// It holds the hook to the protocol on the way. The hook ends with 0.
  /// Standard output is what the agent reads as an answer. A message for
  /// the agent is within the budget of the gate and ends with the path of
  /// a full report that exists. A message for the person is within its own
  /// budget. Standard error holds nothing, or the notice of a gate that
  /// could not run.
  factory TurnEndAnswer.read(
    ActivatedRun run, {
    required Duration took,
    required String root,
    required SaidAtTurnEnd Function(String out) said,
  }) {
    if (run.exitCode != 0) {
      fail(
        'The turn-end hook ended with ${run.exitCode}:\n${run.out}\n'
        '${run.err}',
      );
    }
    final (:agent, :message, :toPerson) = said(run.out);
    final fullReport = message == null ? null : _fullReportOf(message, root);
    if (toPerson != null && toPerson.length > personNoticeBudget) {
      fail(
        'The message for the person has ${toPerson.length} characters, and '
        'its budget is $personNoticeBudget:\n$toPerson',
      );
    }
    final couldNotRun =
        agent == Agent.stops &&
        (toPerson?.startsWith('assay gate: COULD NOT RUN') ?? false);
    if (run.err != (couldNotRun ? '$toPerson\n' : '')) {
      fail('The turn-end hook wrote on standard error:\n${run.err}');
    }
    return TurnEndAnswer._(
      agent: agent,
      message: message,
      toPerson: toPerson,
      err: run.err,
      took: took,
      fullReport: fullReport,
    );
  }

  TurnEndAnswer._({
    required this.agent,
    required this.message,
    required this.toPerson,
    required this.err,
    required this.took,
    required String? fullReport,
  }) : _fullReport = fullReport;

  /// What follows for the agent.
  final Agent agent;

  /// The message of the gate that the agent is given: the reason of a
  /// block or the additional context. `null` where the agent stops.
  final String? message;

  /// What the person is shown as a warning, or `null`.
  final String? toPerson;

  /// What the hook wrote on standard error.
  final String err;

  /// How long the hook took.
  final Duration took;

  final String? _fullReport;

  /// The full report that the last line of [message] names, as the file
  /// held it when the hook had answered: the next turn end writes it anew.
  String get fullReport =>
      _fullReport ?? fail('The agent was given no message: $this.');

  /// The full report that [message], a message of the gate for the agent,
  /// names in its last line, as the file in the project at [root] holds
  /// it. The message is within the budget of the gate.
  static String _fullReportOf(String message, String root) {
    if (message.length > GateMessage.budget) {
      fail(
        'The message has ${message.length} characters, and the budget is '
        '${GateMessage.budget}:\n$message',
      );
    }
    final foot = LineSplitter.split(message).lastOrNull ?? '';
    const head = 'Full report: ';
    if (!foot.startsWith(head)) {
      fail('The message does not end with the path of the full report: $foot');
    }
    final path = foot.substring(head.length);
    final report = File(pathIn(root, path));
    if (!report.existsSync()) {
      fail('The message names the full report $path, which is not there.');
    }
    return report.readAsStringSync();
  }

  @override
  String toString() => switch (agent) {
    Agent.blocked => 'the agent is blocked',
    Agent.handedNews => 'the agent is handed news',
    Agent.stops when toPerson == null => 'the agent stops, nothing is said',
    Agent.stops => 'the agent stops, the person is shown a notice',
  };
}

/// What [out], the standard output of the turn-end hook, says, read as
/// Claude Code reads it: nothing, which lets the agent stop, or one JSON
/// object on one line: the decision that blocks with its reason, the
/// additional context of the event, a message for the person, or one of
/// the first two with such a message.
SaidAtTurnEnd saidToClaudeCode(String out) {
  if (out.isEmpty) return (agent: Agent.stops, message: null, toPerson: null);
  final decision = {..._objectIn(out)};
  final toPerson = switch (decision.remove('systemMessage')) {
    final String text => text,
    null => null,
    _ => _unknown(out),
  };
  return switch (decision) {
    {'decision': 'block', 'reason': final String reason}
        when decision.length == 2 =>
      (agent: Agent.blocked, message: reason, toPerson: toPerson),
    {
      'hookSpecificOutput':
          {
            'hookEventName': 'Stop',
            'additionalContext': final String context,
          } &&
          final Map<String, Object?> specific,
    }
        when decision.length == 1 && specific.length == 2 =>
      (agent: Agent.handedNews, message: context, toPerson: toPerson),
    final rest when rest.isEmpty && toPerson != null => (
      agent: Agent.stops,
      message: null,
      toPerson: toPerson,
    ),
    _ => _unknown(out),
  };
}

/// The one JSON object that [out] holds on one line, the standard output
/// of the turn-end hook where it is not empty.
Map<String, Object?> _objectIn(String out) {
  if (!out.endsWith('\n') || LineSplitter.split(out).length != 1) {
    _unknown(out);
  }
  final Object? answer;
  try {
    answer = jsonDecode(out);
  } on FormatException {
    _unknown(out);
  }
  if (answer is! Map<String, Object?> || answer.isEmpty) _unknown(out);
  return answer;
}

/// Fails the test, because [out] is not what the turn-end hook may print.
Never _unknown(String out) => fail('The turn-end hook printed:\n$out');

Matcher _answers(Agent agent, Object? message, Object? toPerson) =>
    isA<TurnEndAnswer>()
        .having((answer) => answer.agent, 'what the agent does', agent)
        .having((answer) => answer.message, 'the message of the gate', message)
        .having(
          (answer) => answer.toPerson,
          'what the person is shown',
          toPerson,
        );

/// Matches the answer that keeps the agent from stopping, with a message
/// of the gate that matches [message] as the reason. The person is shown
/// what matches [toPerson], which is nothing unless given.
Matcher blocksWith(Object message, {Object? toPerson}) =>
    _answers(Agent.blocked, message, toPerson);

/// Matches the answer of a gate that passes with something new: the agent
/// is handed a message of the gate that matches [message], and goes on
/// for one round. The person is shown nothing.
Matcher handsOver(Object message) => _answers(Agent.handedNews, message, null);

/// Matches the answer that is no output at all: the agent stops, and
/// neither the agent nor the person is told anything.
final Matcher letsTheAgentStopWithoutAWord = _answers(Agent.stops, null, null);

/// Matches the answer that lets the agent stop, hands it nothing, and
/// shows the person what matches [toPerson].
Matcher letsTheAgentStopAndShowsThePerson(Object toPerson) =>
    _answers(Agent.stops, null, toPerson);
