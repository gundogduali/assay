/// What differs between the agents whose sessions the end-to-end tests
/// play through the agent plugin: which hooks file wires the hooks and how
/// a wired command is run, the inputs of the hooks, how an edit is told to
/// the hook after an edit, and how the answer of the hook at turn end is
/// read.
///
/// A session of Claude Code runs the commands of `hooks/claude-code.json`
/// with `sh -c`, as Claude Code runs them, with the variables it gives a
/// hook of a plugin, `CLAUDE_PLUGIN_ROOT`, `CLAUDE_PLUGIN_DATA` and
/// `CLAUDE_PROJECT_DIR`; it tells each edit with the tool `Write` or
/// `Edit`, one file each. A session of Codex runs the commands of
/// `hooks/codex.json` with the plugin's root and data directory written in
/// place of their names in the text, as Codex does, by `sh -c` in the
/// directory the session works in, with `PLUGIN_ROOT` and `PLUGIN_DATA` and
/// Claude Code's two names at the same values; it tells each edit as one
/// patch of the tool `apply_patch`, and reads the answer as strictly as
/// Codex reads it.
library;

import 'dart:convert';

import 'package:test/test.dart';

import 'codex_patch.dart';
import 'codex_protocol.dart';
import 'codex_wiring.dart';
import 'plugin_runs.dart';
import 'turn_end_answers.dart';

/// The three hooks of the agent plugin, by what they are for, whichever
/// agent runs them.
enum PluginHook {
  /// The hook at session start.
  sessionStart,

  /// The hook after an edit.
  afterEdit,

  /// The hook at turn end.
  turnEnd,
}

/// Where a hook of a session runs: the session's identifier, and the
/// directory the agent works in, which is where the hook starts.
typedef HookPlace = ({String session, String workingDirectory});

/// What the agent did with one use of its edit tool, which the session has
/// done to the files of the project before the hook after an edit runs.
sealed class PlayedEdit {
  const PlayedEdit();
}

/// The agent wrote [content] whole to the file at [path], an absolute
/// path, which held [before], or was no file where that is `null`.
final class PlayedWrite extends PlayedEdit {
  /// Creates the write.
  const PlayedWrite({
    required this.path,
    required this.relative,
    required this.before,
    required this.content,
  });

  /// The file, by its absolute path.
  final String path;

  /// The file, by its path relative to the project root.
  final String relative;

  /// What the file held before, or `null` where there was no file.
  final String? before;

  /// What the agent wrote.
  final String content;
}

/// The agent replaced [replace], which the file at [path] held once in
/// [before], with [by].
final class PlayedReplacement extends PlayedEdit {
  /// Creates the replacement.
  const PlayedReplacement({
    required this.path,
    required this.relative,
    required this.before,
    required this.replace,
    required this.by,
  });

  /// The file, by its absolute path.
  final String path;

  /// The file, by its path relative to the project root.
  final String relative;

  /// What the file held before.
  final String before;

  /// The text that was replaced.
  final String replace;

  /// The text that replaced it.
  final String by;
}

/// Codex applied [patch] with its tool `apply_patch`.
final class PlayedPatch extends PlayedEdit {
  /// Creates the use of `apply_patch` with [patch].
  const PlayedPatch(this.patch);

  /// The patch that applied.
  final CodexPatch patch;
}

/// The names of the variables a hook of the plugin reads under either
/// agent, which the tests set themselves and never inherit.
bool isAgentVariable(String name) =>
    name.startsWith('CLAUDE_') ||
    const {'PLUGIN_ROOT', 'PLUGIN_DATA', 'ASSAY_COMMAND'}.contains(name);

/// What differs between the agents whose sessions the tests play.
sealed class AgentDialect {
  const AgentDialect();

  /// The agent, as the lines the tests print name it.
  String get agent;

  /// The command of [hook] as the agent runs it with `sh -c`, from the
  /// plugin's hooks file for the agent, where the plugin's data directory
  /// is [pluginData].
  String commandOf(PluginHook hook, {required String pluginData});

  /// The variables the agent gives a hook of the plugin in a project at
  /// [root], with the plugin's data directory [pluginData], and assay
  /// reached by [route].
  Map<String, String> variablesOf({
    required String root,
    required String pluginData,
    required AssayRoute route,
  });

  /// The input of the hook at session start, of a session that started as
  /// [source] says.
  String sessionStartInput(HookPlace at, String source);

  /// The input of the hook after [edit].
  String afterEditInput(HookPlace at, PlayedEdit edit);

  /// The input of the hook at turn end, which says whether the agent is
  /// [alreadyContinuing] because of an earlier block.
  String turnEndInput(HookPlace at, {required bool alreadyContinuing});

  /// What [out], what the hook at turn end printed, says, read as the
  /// agent reads it.
  SaidAtTurnEnd saidIn(String out);
}

/// Claude Code, whose sessions the tests have played from the first.
final class ClaudeCodeDialect extends AgentDialect {
  /// Creates the dialect.
  const ClaudeCodeDialect();

  @override
  String get agent => 'Claude Code';

  @override
  String commandOf(PluginHook hook, {required String pluginData}) =>
      wiredHooks()[ClaudeCodeHook.values.byName(hook.name)]?.command ??
      fail('The plugin wires no $hook.');

  @override
  Map<String, String> variablesOf({
    required String root,
    required String pluginData,
    required AssayRoute route,
  }) => {
    'CLAUDE_PLUGIN_ROOT': pluginRoot(),
    'CLAUDE_PLUGIN_DATA': pluginData,
    'CLAUDE_PROJECT_DIR': root,
    if (route == AssayRoute.bySetting)
      'CLAUDE_PLUGIN_OPTION_ASSAY_COMMAND': assayCommandSetting,
  };

  /// What every hook input holds, for the event [event], and [more].
  String _input(HookPlace at, String event, Map<String, Object?> more) =>
      jsonEncode({
        'session_id': at.session,
        'transcript_path':
            '/Users/someone/.claude/projects/p/${at.session}.jsonl',
        'cwd': at.workingDirectory,
        'permission_mode': 'default',
        'hook_event_name': event,
        ...more,
      });

  @override
  String sessionStartInput(HookPlace at, String source) =>
      _input(at, 'SessionStart', {'source': source, 'model': 'a-model'});

  @override
  String afterEditInput(HookPlace at, PlayedEdit edit) {
    final (tool, toolInput, toolResponse) = switch (edit) {
      PlayedWrite(:final path, :final before, :final content) => (
        'Write',
        {'file_path': path, 'content': content},
        {'filePath': path, 'type': before == null ? 'create' : 'update'},
      ),
      PlayedReplacement(:final path, :final replace, :final by) => (
        'Edit',
        {
          'file_path': path,
          'old_string': replace,
          'new_string': by,
          'replace_all': false,
        },
        {
          'filePath': path,
          'oldString': replace,
          'newString': by,
          'replaceAll': false,
        },
      ),
      PlayedPatch() => fail('Claude Code has no tool apply_patch.'),
    };
    return _input(at, 'PostToolUse', {
      'tool_name': tool,
      'tool_input': toolInput,
      'tool_response': toolResponse,
      'tool_use_id': 'toolu_01ABC123',
      'duration_ms': 12,
    });
  }

  @override
  String turnEndInput(HookPlace at, {required bool alreadyContinuing}) =>
      _input(at, 'Stop', {
        'stop_hook_active': alreadyContinuing,
        'last_assistant_message': 'I have completed the refactoring.',
        'background_tasks': <Object?>[],
        'session_crons': <Object?>[],
      });

  @override
  SaidAtTurnEnd saidIn(String out) => saidToClaudeCode(out);
}

/// Codex, which runs the hooks of `hooks/codex.json`.
final class CodexDialect extends AgentDialect {
  /// Creates the dialect.
  const CodexDialect();

  @override
  String get agent => 'Codex';

  @override
  String commandOf(PluginHook hook, {required String pluginData}) =>
      codexCommandLine(
        codexWiredCommand(pluginRoot(), CodexHook.values.byName(hook.name)),
        codexPluginVariables(pluginRoot(), pluginData),
      );

  /// Codex's variables and Claude Code's two names of the plugin's root
  /// and data directory, and no `CLAUDE_PROJECT_DIR`: under Codex the
  /// project root is the directory the hook runs in.
  @override
  Map<String, String> variablesOf({
    required String root,
    required String pluginData,
    required AssayRoute route,
  }) => {
    ...codexPluginVariables(pluginRoot(), pluginData),
    if (route == AssayRoute.bySetting) 'ASSAY_COMMAND': assayCommandSetting,
  };

  /// The fields of [at] that every input names.
  Map<String, Object?> _of(HookPlace at) => {
    'session_id': at.session,
    'transcript_path':
        '/Users/someone/.codex/sessions/2026/11/27/'
        'rollout-2026-11-27T09-00-00-${at.session}.jsonl',
    'cwd': at.workingDirectory,
  };

  @override
  String sessionStartInput(HookPlace at, String source) =>
      codexSessionStartInput(source, _of(at));

  @override
  String afterEditInput(HookPlace at, PlayedEdit edit) {
    final patch = switch (edit) {
      PlayedWrite(:final relative, before: null, :final content) => CodexPatch([
        AddedFile(relative, content),
      ]),
      PlayedWrite(:final relative, :final before?, :final content) =>
        CodexPatch([
          UpdatedFile(relative, [PatchChunk(before, content)]),
        ]),
      PlayedReplacement(:final relative, :final before, :final replace) =>
        CodexPatch([
          UpdatedFile(relative, [
            PatchChunk.replacing(before, replace: replace, by: edit.by),
          ]),
        ]),
      PlayedPatch(:final patch) => patch,
    };
    return codexAfterToolInput(
      'apply_patch',
      {'command': patch.text},
      toolResponse: patch.summary,
      more: _of(at),
    );
  }

  @override
  String turnEndInput(HookPlace at, {required bool alreadyContinuing}) =>
      codexStopInput({..._of(at), 'stop_hook_active': alreadyContinuing});

  /// What Codex makes of [out]: the agent is blocked by a reason, and else
  /// stops; it is never handed news, which is the person's alone.
  @override
  SaidAtTurnEnd saidIn(String out) {
    final answer = readCodexStopOutput(out);
    return (
      agent: answer.blocks ? Agent.blocked : Agent.stops,
      message: answer.reason,
      toPerson: answer.shown,
    );
  }
}
