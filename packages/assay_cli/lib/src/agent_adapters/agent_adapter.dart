import 'package:assay_cli/src/ledger/file_touch.dart';
import 'package:assay_cli/src/result/result.dart';
import 'package:meta/meta.dart';

/// The agent adapter of one AI coding agent: the translator between the
/// hook protocol of that agent and assay's own agent-neutral forms.
///
/// It translates in both directions and does nothing else: the input of
/// the agent's hook at session start becomes a [SessionStart], the input
/// of its hook after an edit becomes a [FileTouch], the input of its
/// turn-end hook becomes a [TurnEnd], and the result of the gate, or what
/// the person is told when the agent is released from a gate that still
/// fails or the gate could not run, becomes a [HookAnswer].
/// It reads no file and judges nothing, and neither the gate nor the
/// session ledger knows anything of the protocol: every detail of it is in
/// the adapter.
abstract interface class AgentAdapter {
  /// What [input], the input of the agent's hook at session start, says.
  ///
  /// Throws a [FormatException] when [input] is not such an input.
  SessionStart readSessionStart(String input);

  /// What [input], the input of the agent's turn-end hook, says.
  ///
  /// Throws a [FormatException] when [input] is not such an input.
  TurnEnd readTurnEnd(String input);

  /// The touch of a file that [input] tells of, the input of the agent's
  /// hook after an edit; `null` when the input tells of nothing that
  /// writes a file.
  ///
  /// Throws a [FormatException] when [input] is not such an input.
  FileTouch? readFileTouch(String input);

  /// The answer to the agent for [result], a result of the gate: whether
  /// the agent may stop, and what it is told.
  ///
  /// [toPerson] is what the gate tells the person besides, or `null`. It
  /// is shown to the person and changes nothing of what the agent is
  /// answered: a gate that fails still holds the agent, and a gate that
  /// passes still lets it stop.
  HookAnswer answerTo(AssayResult result, {String? toPerson});

  /// The answer when the agent is released from a gate that still fails:
  /// one that lets the agent stop, hands it nothing more, and shows
  /// [toPerson] to the person. The gate has judged and fails in the state
  /// the agent was last blocked in: the agent was given the message then
  /// and has changed nothing since. Whether that is so is the gate's to
  /// say; the adapter only gives the answer its form.
  HookAnswer released(String toPerson);

  /// The answer when the gate could not run: one that lets the agent stop,
  /// hands it nothing, and shows [toPerson] to the person. Nothing was
  /// judged; that is no verdict, and nothing the agent can put right, so a
  /// tool that fails must not trap the agent.
  HookAnswer couldNotRun(String toPerson);
}

/// What the input of an agent's hook at session start says: which session
/// starts, and whether it opens.
@immutable
final class SessionStart {
  /// Creates what a session-start hook input says.
  const SessionStart({required this.session, required this.opens});

  /// The identifier the agent gives the session that starts.
  final String session;

  /// Whether the session opens: nothing was done in it before. It does not
  /// where the session goes on from earlier work, as one that is resumed
  /// does; an agent starts such a session again, and what it did before
  /// lies before this start.
  final bool opens;
}

/// What the input of an agent's turn-end hook says: whose turn ends. The
/// gate judges on every call and wherever the agent works, so whatever
/// else an agent says at turn end is not read.
@immutable
final class TurnEnd {
  /// Creates what a turn-end hook input says.
  const TurnEnd({required this.session});

  /// The identifier the agent gives the session whose turn ends.
  final String session;
}

/// What a hook answers its agent with: what it writes and how it ends.
@immutable
final class HookAnswer {
  /// Creates an answer.
  const HookAnswer({required this.exitCode, this.out = '', this.err = ''});

  /// What the hook writes on standard output.
  final String out;

  /// What the hook writes on standard error.
  final String err;

  /// The exit code of the hook.
  final int exitCode;
}

/// The option by which the command line is told the agent whose hook
/// starts it.
const agentOption = 'agent';

/// Whether [arguments], those of the command-line program, name an agent:
/// the program is then started by a hook of that agent, and what it writes
/// and how it ends is read by the agent and not by a person.
bool namesAnAgent(List<String> arguments) => arguments.any(
  (argument) => argument == _agentFlag || argument.startsWith('$_agentFlag='),
);

/// The name [arguments], those of the command-line program, give their
/// `--agent` option, whether or not it is the name of an agent; `null`
/// when they give it none.
String? agentNamedIn(List<String> arguments) {
  for (final (index, argument) in arguments.indexed) {
    if (argument.startsWith('$_agentFlag=')) {
      return argument.substring(_agentFlag.length + 1);
    }
    if (argument == _agentFlag) return arguments.elementAtOrNull(index + 1);
  }
  return null;
}

const _agentFlag = '--$agentOption';
