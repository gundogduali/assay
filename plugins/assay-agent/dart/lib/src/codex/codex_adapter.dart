import 'dart:convert';

import 'package:assay_agent/src/agent/agent_adapter.dart';
import 'package:assay_agent/src/assay_program/assay_location.dart';
import 'package:assay_agent/src/codex/apply_patch.dart';
import 'package:assay_agent/src/ledger/file_touch.dart';
import 'package:assay_agent/src/turn_end/turn_end_answer.dart';

/// The agent adapter of Codex: for a hook of its event `SessionStart`,
/// which runs when a session starts or starts again, for a hook of its
/// event `Stop`, which runs at turn end, when the agent has finished
/// responding, and for a hook of its event `PostToolUse`, which runs after
/// a tool ran and succeeded.
///
/// The inputs are the ones that Codex's hook documentation and the schemas
/// of its hook inputs name. Each names the event in `hook_event_name` and
/// the session in `session_id`, and they are read for those in one way;
/// every other field may be missing, so that a field Codex adds or drops
/// in a later version breaks nothing. Of the input at session start the
/// adapter reads `source` besides, which says how the session started. Of
/// the input at turn end it reads nothing else. Of the input after a tool
/// it reads `tool_name`, and of the tool `apply_patch`, the one with which
/// Codex edits files, `tool_input.command`: the text of the patch, which
/// [Patch.read] reads.
///
/// Codex hands its hooks nothing of the plugin's own besides the inputs:
/// it runs them in the directory the session works in, which is the
/// project root, and a plugin of Codex has no settings, so that the command
/// of assay is the environment variable `ASSAY_COMMAND`, which reaches the
/// hooks from the environment Codex runs in.
final class CodexAdapter implements AgentAdapter {
  /// Creates the adapter.
  const CodexAdapter();

  /// The name the plugin's launchers know the agent by.
  static const name = 'codex';

  /// The event whose hooks run when a session starts, and when it starts
  /// again.
  static const _sessionStart = 'SessionStart';

  /// The ways of starting, as `source` names them, in which a session
  /// opens: a new session, the one after the conversation was cleared, and
  /// one forked from another session. The others Codex names are a session
  /// that is resumed and one whose conversation was compacted: both go on
  /// from earlier work.
  static const _opening = {'startup', 'clear', 'fork'};

  /// The event whose hooks run at turn end.
  static const _turnEnd = 'Stop';

  /// The event whose hooks run after a tool ran.
  static const _afterTool = 'PostToolUse';

  /// The tool with which Codex edits files.
  static const _editTool = 'apply_patch';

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

  /// The session whose turn ends. Whether Codex already continued the turn
  /// because of an earlier block, `stop_hook_active`, is not read: the
  /// gate judges at every turn end.
  @override
  String readTurnEnd(String input) => _read(input, event: _turnEnd).session;

  /// The touches of files that [input] tells of: one for each file the
  /// patch of `apply_patch` names, in its order, and none for any other
  /// tool. Codex runs the hook only after a patch applied, so every file it
  /// names was touched.
  ///
  /// A file the patch adds is a new file. A file it updates was patched,
  /// and a file it updates several times was patched once by all of their
  /// chunks in their order, as the hook runs once the whole patch applied.
  /// A file it moves is removed at its old path and is a new file at the
  /// new one. A file it deletes is removed. A patch that names its own
  /// environment touches no file of the project: the hook cannot tell
  /// which directory that environment holds.
  ///
  /// Throws a [FormatException] when [input] is not the input of a hook
  /// after a tool ran, or its patch is no patch. The input of another
  /// event is none: before a tool ran, the file does not hold the edit yet.
  @override
  List<FileTouch> readFileTouches(String input) {
    final (:session, :content) = _read(input, event: _afterTool);
    if (_textOf(content, 'tool_name', _theInput) != _editTool) return const [];
    final toolInput = content['tool_input'];
    if (toolInput is! Map<String, Object?>) {
      throw const FormatException(
        'The hook input has no `tool_input` that is a JSON object',
      );
    }
    final patch = Patch.read(
      _textOf(toolInput, 'command', 'The `tool_input` of `$_editTool`'),
    );
    if (patch.environment != null) return const [];
    return [
      for (final (file, change) in _changesOf(patch))
        FileTouch(session: session, file: file, change: change),
    ];
  }

  /// What [patch] did to each file it names, in its order.
  static Iterable<(String, FileChange)> _changesOf(Patch patch) sync* {
    final patched = <String>{};
    for (final hunk in patch.hunks) {
      switch (hunk) {
        case AddFileHunk(:final path):
          yield (path, const FileWritten(existedBefore: false));
        case DeleteFileHunk(:final path):
          yield (path, const FileRemoved());
        case UpdateFileHunk(:final path, movedTo: final movedTo?):
          yield (path, const FileRemoved());
          yield (movedTo, const FileWritten(existedBefore: false));
        case UpdateFileHunk(:final path):
          // A later update of a file already patched is in the first.
          if (patched.add(path)) {
            yield (path, PatchApplied(_replacementsOf(patch, path)));
          }
      }
    }
  }

  /// The replacements of every update of [patch] that patches the file at
  /// [path] where it stands, in their order; a chunk that only names lines
  /// that stay replaces nothing.
  static List<TextReplaced> _replacementsOf(Patch patch, String path) => [
    for (final hunk in patch.hunks)
      if (hunk case UpdateFileHunk(
        movedTo: null,
        path: final patched,
        :final chunks,
      ) when patched == path)
        for (final chunk in chunks)
          if (chunk.before != chunk.after) chunk,
  ];

  /// The environment variable `ASSAY_COMMAND`, which the person sets where
  /// Codex runs: the plugins of Codex have no settings of their own.
  @override
  AssaySetting get assaySetting => const AssaySetting(
    variable: 'ASSAY_COMMAND',
    named: 'the environment variable `ASSAY_COMMAND`',
    place: 'the environment variable `ASSAY_COMMAND`',
  );

  /// The project root: [current], the directory the hook runs in, which is
  /// the one the session works in. Nothing in [environment] is read, also
  /// not `CLAUDE_PROJECT_DIR`, which a Codex started from a session of
  /// Claude Code inherits.
  @override
  String projectRootIn(
    Map<String, String> environment, {
    required String current,
  }) => current;

  /// Codex's hook at turn end hands the agent a text only as the reason of
  /// a block, which Codex makes the prompt of a continuation of the turn:
  /// the news of a gate that passes is shown to the person alone. And Codex
  /// continues a turn on every block, without a count: the turn end itself
  /// releases the agent after eight blocks in a row with no state to
  /// compare.
  @override
  AgentCapabilities get capabilities => const AgentCapabilities(
    handsNewsToAgent: false,
    blocksWithoutStateInARow: _blocksInARow,
  );

  /// The most blocks in a row with no state to compare at which the agent
  /// is held: as many as Claude Code allows its hooks before it ends a turn
  /// itself, so that the agent of either is held as long.
  static const _blocksInARow = 8;

  /// What every hook input of Codex holds, read from [input], the input of
  /// a hook of [event]: the identifier of the session, and the JSON object
  /// the input is.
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
  /// that was ended: only with 0 does Codex read what the hook printed as
  /// its decision; 2 would block the agent with standard error as the
  /// reason, and any other code is a hook that failed.
  ///
  /// To a gate that fails it is the JSON object that blocks the stop with
  /// the message as its reason, which Codex hands the agent as the prompt
  /// of a continuation of the turn. To every other answer it is the JSON
  /// object that holds what the person is told and nothing else, where
  /// there is something to tell, and else no output: nothing keeps the
  /// agent from stopping, and nothing reaches it. That is so for a gate
  /// that passes with something new as well, whose news is the first of
  /// what the person is told, since the agent takes none.
  ///
  /// What the person is told goes into the same object as its
  /// [_forPerson] field, which Codex shows as a warning. Codex reads the
  /// object strictly: a field that is not one of its event's makes the
  /// whole answer invalid, and so there is never one. Where the gate could
  /// not run, what the person is told is on standard error as well, before
  /// whoever starts the hook by hand. The warnings of the run are on
  /// standard error, one to a line, before it.
  ///
  /// The object is all there is on standard output, on one line: other text
  /// there is no answer Codex reads, and nothing is decided.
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
  ) => switch (answer.kind) {
    TurnEndKind.block => {
      'decision': 'block',
      'reason': answer.toAgent ?? '',
      ...shown,
    },
    TurnEndKind.passWithNews ||
    TurnEndKind.silentPass ||
    TurnEndKind.stillFailing ||
    TurnEndKind.couldNotRun => shown,
    TurnEndKind.ended => const {},
  };

  /// What the exit code of a program that a signal ended is, before the
  /// number of the signal is added, as a POSIX shell gives it.
  static const _endedBy = 128;

  /// The field of the JSON object a hook prints whose text Codex shows to
  /// the person as a warning; the event at turn end takes it beside a
  /// block.
  static const _forPerson = 'systemMessage';
}
