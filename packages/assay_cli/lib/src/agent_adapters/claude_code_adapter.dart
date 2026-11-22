import 'dart:convert';

import 'package:assay_cli/src/agent_adapters/agent_adapter.dart';
import 'package:assay_cli/src/ledger/file_touch.dart';
import 'package:assay_cli/src/result/gate_details.dart';
import 'package:assay_cli/src/result/result.dart';
import 'package:assay_cli/src/result/verdict.dart';

/// The agent adapter of Claude Code: for a hook of its event
/// `SessionStart`, which runs when a session starts or starts again, for a
/// hook of its event `Stop`, which runs at turn end, when the agent has
/// finished responding, and for a hook of its event `PostToolUse`, which
/// runs after a tool ran.
///
/// The inputs are the ones that agent's hook documentation names. Each
/// names the event in `hook_event_name` and the session in `session_id`,
/// and they are read for those in one way. Of the input at session start
/// the adapter reads `source` besides, which says how the session started.
/// Of the input at turn end it reads nothing else. Of the input after a
/// tool it reads `tool_name` and
/// `tool_input`; of the tool `Edit` its `file_path`, `old_string` and
/// `new_string`; of the tool `Write` its `file_path`, and from
/// `tool_response` the `type`, which is `create` for a file that did not
/// exist before.
final class ClaudeCodeAdapter implements AgentAdapter {
  /// Creates the adapter.
  const ClaudeCodeAdapter();

  /// The name the command line knows the agent by.
  static const name = 'claude-code';

  /// The event whose hooks run when a session starts, and when it starts
  /// again.
  static const _sessionStart = 'SessionStart';

  /// The ways of starting, as `source` names them, in which a session
  /// opens: a new session, the one after the conversation was cleared, and
  /// one forked from another session. The others the documentation names
  /// are a session that is resumed and one whose conversation was
  /// compacted: both go on from earlier work.
  static const _opening = {'startup', 'clear', 'fork'};

  /// The event whose hooks run at turn end.
  static const _turnEnd = 'Stop';

  /// The event whose hooks run after a tool ran.
  static const _afterTool = 'PostToolUse';

  /// What [input] says of the session that starts. A way of starting the
  /// adapter does not know is not taken for a session that opens: the
  /// session is then not held to have been observed from its start.
  @override
  SessionStart readSessionStart(String input) {
    final (:session, :content) = _read(input, event: _sessionStart);
    return SessionStart(
      session: session,
      opens: _opening.contains(_textOf(content, 'source', _theInput)),
    );
  }

  @override
  TurnEnd readTurnEnd(String input) =>
      TurnEnd(session: _read(input, event: _turnEnd).session);

  /// The touch of a file that [input] tells of, and `null` for a tool that
  /// is not known to write a file: there is nothing to record then.
  ///
  /// Throws a [FormatException] when [input] is not the input of a hook
  /// after a tool ran. The input of another event is none: before a tool
  /// ran, the file does not hold the edit yet.
  @override
  FileTouch? readFileTouch(String input) {
    final (:session, :content) = _read(input, event: _afterTool);
    final tool = _textOf(content, 'tool_name', _theInput);
    final toolInput = content['tool_input'];
    if (toolInput is! Map<String, Object?>) {
      throw const FormatException(
        'The hook input has no `tool_input` that is a JSON object',
      );
    }
    final place = 'The `tool_input` of `$tool`';
    final FileChange change;
    switch (tool) {
      case 'Edit':
        change = TextReplaced(
          before: _textOf(toolInput, 'old_string', place),
          after: _textOf(toolInput, 'new_string', place),
        );
      case 'Write':
        change = FileWritten(
          existedBefore: switch (content['tool_response']) {
            {'type': 'create'} => false,
            _ => true,
          },
        );
      default:
        return null;
    }
    return FileTouch(
      session: session,
      file: _textOf(toolInput, 'file_path', place),
      change: change,
    );
  }

  /// What every hook input of Claude Code holds, read from [input], the
  /// input of a hook of [event]: the identifier of the session, and the
  /// JSON object the input is.
  ///
  /// Throws a [FormatException] when [input] is no JSON object, is the
  /// input of another event, or names no session.
  static ({String session, Map<String, Object?> content}) _read(
    String input, {
    required String event,
  }) {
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
    final named = content['hook_event_name'];
    if (named != event) {
      throw FormatException(
        'The hook input is the one of the event `$named`, and not of '
        '`$event`',
      );
    }
    final session = _textOf(content, 'session_id', _theInput);
    if (session.isEmpty) {
      throw const FormatException('The hook input names an empty `session_id`');
    }
    return (session: session, content: content);
  }

  static const _theInput = 'The hook input';

  /// The text that [object], which [place] names, holds under [name].
  static String _textOf(
    Map<String, Object?> object,
    String name,
    String place,
  ) => switch (object[name]) {
    final String text => text,
    null => throw FormatException('$place has no `$name`'),
    _ => throw FormatException('$place has a `$name` that is not a text'),
  };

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
  /// [toPerson] goes into the same object as its [_forPerson] field, and
  /// is the whole object where the agent is told nothing.
  ///
  /// The object is all there is on standard output, on one line: with
  /// anything else around it Claude Code reads the output as plain text,
  /// and nothing is decided. The message is within its budget of
  /// [GateMessage.budget] characters, which is below the 10,000 that
  /// Claude Code lets additional context have before it cuts it down to a
  /// preview.
  @override
  HookAnswer answerTo(AssayResult result, {String? toPerson}) {
    final message = switch (result.gate) {
      final gate? => gate.message,
      null => throw ArgumentError.value(
        result,
        'result',
        'The result is not one of the gate.',
      ),
    };
    final shown = {_forPerson: ?toPerson};
    if (result.verdict == Verdict.fail) {
      return _printed({'decision': 'block', 'reason': message.text, ...shown});
    }
    if (!message.deliver) {
      return shown.isEmpty ? const HookAnswer(exitCode: 0) : _printed(shown);
    }
    return _printed({
      'hookSpecificOutput': {
        'hookEventName': _turnEnd,
        'additionalContext': message.text,
      },
      ...shown,
    });
  }

  /// The answer when the agent is released from a gate that still fails:
  /// the JSON object that holds [toPerson] as its [_forPerson] field and
  /// nothing else, with the exit code 0. It has no decision, so nothing in
  /// it keeps the agent from stopping, and no field that reaches the
  /// agent: the agent was given the message of the gate when it was
  /// blocked.
  @override
  HookAnswer released(String toPerson) => _printed({_forPerson: toPerson});

  /// The answer when the gate could not run: the JSON object that holds
  /// [toPerson] as its [_forPerson] field and nothing else, with the exit
  /// code 0. Nothing in it keeps the agent from stopping, and nothing in
  /// it is for the agent.
  ///
  /// [toPerson] is on standard error as well, which Claude Code shows
  /// neither to the agent nor to the person when a hook ends with 0: it is
  /// in the debug log of Claude Code, and before whoever starts the hook
  /// by hand.
  @override
  HookAnswer couldNotRun(String toPerson) {
    final answer = _printed({_forPerson: toPerson});
    return HookAnswer(exitCode: 0, out: answer.out, err: '$toPerson\n');
  }

  /// The field of the JSON object a hook prints whose text Claude Code
  /// shows to the person as a warning. Every event that does not discard
  /// what a hook prints takes it, beside whatever else the object decides;
  /// the event at turn end is one of them. Like additional context it is
  /// cut down to a preview above 10,000 characters.
  static const _forPerson = 'systemMessage';

  static HookAnswer _printed(Map<String, Object?> decision) =>
      HookAnswer(exitCode: 0, out: '${jsonEncode(decision)}\n');
}
