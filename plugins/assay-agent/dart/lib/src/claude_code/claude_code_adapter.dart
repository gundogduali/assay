import 'dart:convert';

import 'package:assay_agent/src/agent/agent_adapter.dart';
import 'package:assay_agent/src/assay_program/assay_location.dart';
import 'package:assay_agent/src/ledger/file_touch.dart';
import 'package:assay_agent/src/turn_end/turn_end_answer.dart';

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
/// tool it reads `tool_name` and `tool_input`; of the tool `Edit` its
/// `file_path`, `old_string` and `new_string`; of the tool `Write` its
/// `file_path`, and from `tool_response` the `type`, which is `create` for
/// a file that did not exist before.
///
/// Besides the inputs, Claude Code hands its hooks the project root in
/// `CLAUDE_PROJECT_DIR`, and the plugin's settings each in a variable of
/// its own.
final class ClaudeCodeAdapter implements AgentAdapter {
  /// Creates the adapter.
  const ClaudeCodeAdapter();

  /// The name the plugin's launchers know the agent by.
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
  String readTurnEnd(String input) => _read(input, event: _turnEnd).session;

  /// The touch of a file that [input] tells of, alone, as a tool of Claude
  /// Code touches one file; and none for a tool that is not known to write
  /// a file: there is nothing to record then.
  ///
  /// Throws a [FormatException] when [input] is not the input of a hook
  /// after a tool ran. The input of another event is none: before a tool
  /// ran, the file does not hold the edit yet.
  @override
  List<FileTouch> readFileTouches(String input) => [?_touchOf(input)];

  /// The touch of a file that [input] tells of, or `null` for a tool that
  /// is not known to write a file.
  static FileTouch? _touchOf(String input) {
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

  /// The setting `assay_command` of the plugin, which the person sets when
  /// enabling the plugin, and which Claude Code hands the hooks in a
  /// variable named after it.
  @override
  AssaySetting get assaySetting => const AssaySetting(
    variable: 'CLAUDE_PLUGIN_OPTION_ASSAY_COMMAND',
    named: 'the setting `assay_command` of the agent plugin',
    place: 'the settings of the agent plugin',
  );

  /// The project root: the directory that `CLAUDE_PROJECT_DIR` names in
  /// [environment], where it is set and not empty, and else [current].
  @override
  String projectRootIn(
    Map<String, String> environment, {
    required String current,
  }) => switch (environment['CLAUDE_PROJECT_DIR']) {
    final root? when root.isNotEmpty => root,
    _ => current,
  };

  /// Claude Code hands the agent the message of a gate that passes with
  /// something new as additional context, without holding it, and it
  /// bounds the blocks in a row itself: after its hooks have continued a
  /// turn eight times in a row, it ends the turn and warns the person.
  @override
  AgentCapabilities get capabilities =>
      const AgentCapabilities(handsNewsToAgent: true);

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

  /// The answer to [answer], with the exit code 0 in every case but a run
  /// that was ended: only with 0 does Claude Code read what the hook
  /// printed as its decision, and 2 would block the agent with standard
  /// error as the reason.
  ///
  /// To a gate that fails it is the JSON object that keeps the agent from
  /// stopping, with the message as the reason the agent is given. To a
  /// gate that passes with something new it is the JSON object that hands
  /// the message to the agent as additional context of the event, after
  /// which the agent goes on for a round. To a gate that passes with
  /// nothing new it is no output, and the agent stops. Where the agent is
  /// released from a gate that still fails, or the gate could not run, it
  /// is the JSON object that holds the notice for the person and nothing
  /// else: nothing keeps the agent from stopping, and nothing reaches it.
  ///
  /// What the person is told goes into the same object as its
  /// [_forPerson] field, and is the whole object where the agent is told
  /// nothing. Where the gate could not run it is on standard error as
  /// well, which Claude Code shows neither to the agent nor to the person
  /// when a hook ends with 0: it is in the debug log of Claude Code, and
  /// before whoever starts the hook by hand. The warnings of the run are
  /// on standard error, one to a line, before it.
  ///
  /// The object is all there is on standard output, on one line: with
  /// anything else around it Claude Code reads the output as plain text,
  /// and nothing is decided. The message is within its budget of 8,000
  /// characters, below the 10,000 that Claude Code lets additional context
  /// have before it cuts it down to a preview.
  ///
  /// A run that was ended answers nothing, and ends with the exit code of
  /// a program that its signal ended, which is never 2.
  @override
  HookAnswer answerTo(TurnEndAnswer answer) {
    final toPerson = answer.toPerson.join('\n');
    final decision = _decisionOf(answer, {
      if (toPerson.isNotEmpty) _forPerson: toPerson,
    });
    final couldNotRun = answer.kind == TurnEndKind.couldNotRun;
    return HookAnswer(
      exitCode: switch (answer) {
        TurnEndAnswer(kind: TurnEndKind.ended, endedBy: final signal?) =>
          _endedBy + signal.signalNumber,
        _ => 0,
      },
      out: decision.isEmpty ? '' : '${jsonEncode(decision)}\n',
      err: [
        for (final warning in answer.warnings) '$warning\n',
        if (couldNotRun && toPerson.isNotEmpty) '$toPerson\n',
      ].join(),
    );
  }

  /// The JSON object that the hook prints for [answer], with [shown] as
  /// what the person is shown; empty where it prints nothing.
  static Map<String, Object?> _decisionOf(
    TurnEndAnswer answer,
    Map<String, Object?> shown,
  ) {
    final toAgent = answer.toAgent ?? '';
    return switch (answer.kind) {
      TurnEndKind.block => {'decision': 'block', 'reason': toAgent, ...shown},
      TurnEndKind.passWithNews => {
        'hookSpecificOutput': {
          'hookEventName': _turnEnd,
          'additionalContext': toAgent,
        },
        ...shown,
      },
      TurnEndKind.silentPass ||
      TurnEndKind.stillFailing ||
      TurnEndKind.couldNotRun => shown,
      TurnEndKind.ended => const {},
    };
  }

  /// What the exit code of a program that a signal ended is, before the
  /// number of the signal is added, as a POSIX shell gives it.
  static const _endedBy = 128;

  /// The field of the JSON object a hook prints whose text Claude Code
  /// shows to the person as a warning. Every event that does not discard
  /// what a hook prints takes it, beside whatever else the object decides;
  /// the event at turn end is one of them. Like additional context it is
  /// cut down to a preview above 10,000 characters.
  static const _forPerson = 'systemMessage';
}
