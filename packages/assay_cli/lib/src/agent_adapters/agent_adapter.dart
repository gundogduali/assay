import 'package:assay_cli/src/result/result.dart';
import 'package:meta/meta.dart';

/// The agent adapter of one AI coding agent at turn end: the translator
/// between the hook protocol of that agent and assay's own agent-neutral
/// gate result.
///
/// It translates in both directions and does nothing else: the input of
/// the agent's turn-end hook becomes a [TurnEnd], and the result of the
/// gate, or the reason assay could not run, becomes a [HookAnswer]. It
/// reads no file and judges nothing, and the gate knows nothing of the
/// protocol: every detail of it is in the adapter.
abstract interface class AgentAdapter {
  /// What [input], the input of the agent's turn-end hook, says.
  ///
  /// Throws a [FormatException] when [input] is not such an input.
  TurnEnd readTurnEnd(String input);

  /// The answer to the agent for [result], a result of the gate: whether
  /// the agent may stop, and what it is told.
  HookAnswer answerTo(AssayResult result);

  /// The answer when assay could not run, for the reason [error]: one that
  /// lets the agent stop and shows [error] to the person. Nothing was
  /// judged, and a tool that fails must not trap the agent.
  HookAnswer couldNotRun(String error);
}

/// What the input of an agent's turn-end hook says.
@immutable
final class TurnEnd {
  /// Creates what a turn-end hook input says.
  const TurnEnd({
    required this.session,
    this.workingDirectory,
    this.alreadyContinuing = false,
  });

  /// The identifier the agent gives the session whose turn ends.
  final String session;

  /// The directory the agent works in, or `null` when the input does not
  /// say. It is not the project root: the hook is started in that.
  final String? workingDirectory;

  /// Whether the agent is already continuing because a turn-end hook kept
  /// it from stopping. The gate judges all the same.
  final bool alreadyContinuing;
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
  (argument) =>
      argument == '--$agentOption' || argument.startsWith('--$agentOption='),
);
