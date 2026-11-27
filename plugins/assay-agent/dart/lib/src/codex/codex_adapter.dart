import 'package:assay_agent/src/agent/agent_adapter.dart';
import 'package:assay_agent/src/agent/json_hooks.dart';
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
/// the input at turn end it reads `stop_hook_active` besides, which says
/// whether a block continued the turn. Of the input after a tool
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
    final (:session, :content) = readHookInput(input, event: _sessionStart);
    return SessionStart(
      session: session,
      opens: _opening.contains(
        hookInputText(content, 'source', hookInputPlace),
      ),
    );
  }

  /// The session whose turn ends, and whether Codex already continued the
  /// turn because of an earlier block, `stop_hook_active`: false at the
  /// first turn end of a turn, which Codex starts at every prompt of the
  /// person, and true at every turn end after a block of the turn. A value
  /// that is no boolean says nothing.
  @override
  EndingTurn readTurnEnd(String input) {
    final (:session, :content) = readHookInput(input, event: _turnEnd);
    return EndingTurn(
      session,
      continued: switch (content['stop_hook_active']) {
        final bool active => active,
        _ => null,
      },
    );
  }

  /// The touches of files that [input] tells of: one for each file the
  /// patch of `apply_patch` names, in its order, and none for any other
  /// tool. Codex runs the hook only after a patch applied, so every file it
  /// names was touched.
  ///
  /// A file the patch adds is a new file. A file it updates was patched,
  /// and a file it updates several times was patched once by all of their
  /// chunks in their order, as the hook runs once the whole patch applied.
  /// A file it moves is removed at its old path, and at the new one it is
  /// the file patched by the chunks of its update: undoing them gives what
  /// it held at the old path, so that a file that only moved holds nothing
  /// new. A file it deletes is removed. A patch that names its own
  /// environment touches no file of the project: the hook cannot tell
  /// which directory that environment holds.
  ///
  /// Throws a [FormatException] when [input] is not the input of a hook
  /// after a tool ran, or its patch is no patch. The input of another
  /// event is none: before a tool ran, the file does not hold the edit yet.
  @override
  List<FileTouch> readFileTouches(String input) {
    final (:session, :content) = readHookInput(input, event: _afterTool);
    if (hookInputText(content, 'tool_name', hookInputPlace) != _editTool) {
      return const [];
    }
    final toolInput = content['tool_input'];
    if (toolInput is! Map<String, Object?>) {
      throw const FormatException(
        'The hook input has no `tool_input` that is a JSON object',
      );
    }
    final patch = Patch.read(
      hookInputText(toolInput, 'command', 'The `tool_input` of `$_editTool`'),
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
          yield (movedTo, PatchApplied(_replacing([hunk])));
        case UpdateFileHunk(:final path):
          // A later update of a file already patched is in the first.
          if (patched.add(path)) {
            yield (path, PatchApplied(_replacing(_inPlace(patch, path))));
          }
      }
    }
  }

  /// The updates of [patch] that patch the file at [path] where it stands,
  /// in their order.
  static Iterable<UpdateFileHunk> _inPlace(Patch patch, String path) => patch
      .hunks
      .whereType<UpdateFileHunk>()
      .where((update) => update.movedTo == null && update.path == path);

  /// The replacements of [updates], in their order; a chunk that only
  /// names lines that stay replaces nothing.
  static List<TextReplaced> _replacing(Iterable<UpdateFileHunk> updates) => [
    for (final update in updates)
      for (final chunk in update.chunks)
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
  /// releases the agent after eight blocks in a row of one turn with no
  /// state to compare.
  @override
  AgentCapabilities get capabilities => const AgentCapabilities(
    handsNewsToAgent: false,
    blocksWithoutStateInARow: _blocksInARow,
  );

  /// The most blocks in a row with no state to compare at which the agent
  /// is held: as many as Claude Code allows its hooks before it ends a turn
  /// itself, so that the agent of either is held as long.
  static const _blocksInARow = 8;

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
  /// `systemMessage` field, which Codex shows as a warning. Codex reads the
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
  HookAnswer answerTo(TurnEndAnswer answer) => jsonTurnEndAnswer(answer);
}
