import 'package:assay_agent/src/assay_program/assay_location.dart';
import 'package:assay_agent/src/ledger/file_touch.dart';
import 'package:assay_agent/src/turn_end/turn_end_answer.dart';

/// The agent adapter of one AI coding agent: the translator between the
/// hook protocol of that agent and the plugin's own agent-neutral forms.
///
/// It translates in both directions and does nothing else: the input of
/// the agent's hook at session start becomes a [SessionStart], the input
/// of its hook after an edit becomes the touches of files it tells of,
/// each a [FileTouch], the input of its turn-end hook becomes the
/// [EndingTurn], and the answer of the turn end becomes a [HookAnswer].
/// It also says what the agent hands the hooks besides their inputs: the
/// setting that names the program assay, and the project root; and what
/// the agent can be answered with at turn end, its [AgentCapabilities]. It
/// reads no file and judges nothing, and the rest of the plugin knows
/// nothing of the protocol.
abstract interface class AgentAdapter {
  /// What [input], the input of the agent's hook at session start, says.
  ///
  /// Throws a [FormatException] when [input] is not such an input.
  SessionStart readSessionStart(String input);

  /// What [input], the input of the agent's turn-end hook, says of the
  /// turn that ends.
  ///
  /// Throws a [FormatException] when [input] is not such an input.
  EndingTurn readTurnEnd(String input);

  /// The touches of files that [input] tells of, the input of the agent's
  /// hook after an edit, in the order in which the edit made them, all in
  /// the session the input names; empty when the input tells of nothing
  /// that writes a file. One edit of an agent can touch several files, and
  /// one file more than once.
  ///
  /// Throws a [FormatException] when [input] is not such an input.
  List<FileTouch> readFileTouches(String input);

  /// The setting in which the person names the command that runs the
  /// program assay, as the agent hands it to the hooks.
  AssaySetting get assaySetting;

  /// The directory of the project whose hooks run, as the agent gives it to
  /// them: by [environment], the environment variables of the hook, or as
  /// [current], the directory the hook runs in.
  String projectRootIn(
    Map<String, String> environment, {
    required String current,
  });

  /// What the agent can be answered with at turn end, which the turn end
  /// answers by.
  AgentCapabilities get capabilities;

  /// The answer to the agent for [answer], the answer of the turn end:
  /// whether the agent may stop, what it is handed, and what the person
  /// is shown.
  HookAnswer answerTo(TurnEndAnswer answer);
}

/// What an agent can be answered with at turn end besides a block and a
/// stop, as its adapter declares it, and what the turn end does where it
/// cannot.
final class AgentCapabilities {
  /// Creates the capabilities of an agent.
  const AgentCapabilities({
    required this.handsNewsToAgent,
    this.blocksWithoutStateInARow,
  });

  /// Whether the agent can be handed the message of a gate that passes
  /// with something new, and stop. Where it cannot, as where its hook at
  /// turn end hands the agent a text only by holding it, the turn end
  /// shows the message to the person alone: what is not wrong is no reason
  /// to hold the agent.
  final bool handsNewsToAgent;

  /// The most turn ends in a row at which the turn end blocks the agent
  /// where there is no state of the change to compare with the state it
  /// was last blocked in, as where a changed file could not be read; the
  /// next such turn end releases the agent, and the person is told. Without
  /// a state the turn end cannot tell whether the agent changed anything,
  /// and blocks every time. `null` where the agent bounds such blocks
  /// itself, as Claude Code does, which ends a turn that its hooks have
  /// continued eight times in a row.
  final int? blocksWithoutStateInARow;
}

/// What the input of an agent's hook at session start says: which session
/// starts, and whether it opens.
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

/// What the input of an agent's turn-end hook says: whose turn ends, and
/// whether a block of a turn-end hook already continued the turn.
final class EndingTurn {
  /// Creates what a turn-end hook input says of the turn of [session].
  const EndingTurn(this.session, {this.continued});

  /// The identifier the agent gives the session whose turn ends.
  final String session;

  /// Whether a block at an earlier turn end of the turn continued it:
  /// `false` at the first turn end of a turn, which the person's prompt
  /// started, and `true` at the turn ends after a block held the agent.
  /// `null` where the agent does not say, or its adapter does not read it:
  /// the turn end then holds the agent as it does across turns.
  final bool? continued;
}

/// What a hook answers its agent with: what it writes and how it ends.
final class HookAnswer {
  /// Creates an answer.
  const HookAnswer({required this.exitCode, this.out = '', this.err = ''});

  /// The answer of a hook that writes nothing and lets the agent go on.
  static const nothing = HookAnswer(exitCode: 0);

  /// What the hook writes on standard output.
  final String out;

  /// What the hook writes on standard error.
  final String err;

  /// The exit code of the hook.
  final int exitCode;

  @override
  String toString() => 'HookAnswer($exitCode, $out, $err)';
}
