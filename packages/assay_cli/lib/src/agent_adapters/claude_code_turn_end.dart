import 'dart:convert';

import 'package:assay_cli/src/agent_adapters/agent_adapter.dart';
import 'package:assay_cli/src/commands/exit_codes.dart';
import 'package:assay_cli/src/result/result.dart';

/// The agent adapter of Claude Code at turn end: for a hook of its event
/// `Stop`, which runs when the agent has finished responding.
///
/// The input is the one that agent's hook documentation names. Of it the
/// adapter reads `session_id` and `hook_event_name`, which it needs, and
/// `cwd` and `stop_hook_active`, which it passes on.
final class ClaudeCodeAdapter implements AgentAdapter {
  /// Creates the adapter.
  const ClaudeCodeAdapter();

  /// The name the command line knows the agent by.
  static const name = 'claude-code';

  /// The event whose hooks run at turn end.
  static const _turnEnd = 'Stop';

  @override
  TurnEnd readTurnEnd(String input) {
    final Object? content;
    try {
      content = jsonDecode(input);
    } on FormatException catch (exception) {
      throw FormatException(
        'The hook input is not JSON (${exception.message})',
      );
    }
    if (content is! Map<String, Object?>) {
      throw const FormatException('The hook input is not a JSON object');
    }
    final event = content['hook_event_name'];
    if (event != _turnEnd) {
      throw FormatException(
        'The hook input is the one of the event `$event`, and not of '
        '`$_turnEnd`',
      );
    }
    final session = switch (content['session_id']) {
      final String text => text,
      null => throw const FormatException('The hook input has no `session_id`'),
      _ => throw const FormatException(
        'The hook input has a `session_id` that is not a text',
      ),
    };
    if (session.isEmpty) {
      throw const FormatException('The hook input names an empty `session_id`');
    }
    return TurnEnd(
      session: session,
      workingDirectory: switch (content['cwd']) {
        final String directory => directory,
        _ => null,
      },
      alreadyContinuing: content['stop_hook_active'] == true,
    );
  }

  /// The answer to [result], with the exit code 0 in every case: only
  /// then does Claude Code read what the hook printed as its decision.
  ///
  /// To a gate that fails it is the JSON object that keeps the agent from
  /// stopping, with the message as the reason the agent is given. To a
  /// gate that passes with something new it is the JSON object that hands
  /// the message to the agent as additional context of the event, after
  /// which the agent goes on for a round. To a gate that passes with
  /// nothing new it is no output, and the agent stops.
  ///
  /// The object is all there is on standard output, on one line: with
  /// anything else around it Claude Code reads the output as plain text,
  /// and nothing is decided. The message is within its budget of
  /// [GateMessage.budget] characters, which is below the 10,000 that
  /// Claude Code lets additional context have before it cuts it down to a
  /// preview.
  @override
  HookAnswer answerTo(AssayResult result) {
    final message = switch (result.gate) {
      final gate? => gate.message,
      null => throw ArgumentError.value(
        result,
        'result',
        'The result is not one of the gate.',
      ),
    };
    if (result.verdict == Verdict.fail) {
      return _printed({'decision': 'block', 'reason': message.text});
    }
    if (!message.deliver) return const HookAnswer(exitCode: 0);
    return _printed({
      'hookSpecificOutput': {
        'hookEventName': _turnEnd,
        'additionalContext': message.text,
      },
    });
  }

  /// The answer when assay could not run: [error] on standard error and
  /// [couldNotRunExitCode].
  @override
  HookAnswer couldNotRun(String error) => HookAnswer(
    exitCode: couldNotRunExitCode,
    err: 'assay could not run: $error\n',
  );

  /// The exit code of a hook that could not run: the one assay ends with
  /// whenever it could not run. To Claude Code an exit code other than 0
  /// and 2 is an error of the hook that blocks nothing: the agent stops,
  /// and what the hook wrote on standard error is for the person, never
  /// for the agent. It must never be 2, which keeps the agent from
  /// stopping and hands it standard error as the reason.
  static const couldNotRunExitCode = ExitCodes.couldNotRun;

  static HookAnswer _printed(Map<String, Object?> decision) =>
      HookAnswer(exitCode: 0, out: '${jsonEncode(decision)}\n');
}
