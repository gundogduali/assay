/// The hooks file of the agent plugin for Codex, read as Codex reads it,
/// and its commands made ready to run as Codex runs them: with the values
/// of the variables Codex gives a hook of a plugin written in place of
/// their names in the text.
///
/// Codex reads the hooks of a plugin from the file its manifest names, and
/// writes the root of the installed plugin and its data directory in place
/// of `${PLUGIN_ROOT}` and `${PLUGIN_DATA}` in each command before it runs
/// it, and so of `${CLAUDE_PLUGIN_ROOT}` and `${CLAUDE_PLUGIN_DATA}`, which
/// it sets as well, to the same values, for plugins written for Claude
/// Code. It runs the command with the person's shell, as a login shell, in
/// the directory the session works in, with those variables in the
/// environment besides the session's. This follows Codex's hook
/// documentation and its source at the tag `codexTag` of
/// `codex_protocol.dart`.
library;

import 'dart:convert';
import 'dart:io';

import 'package:test/test.dart';

import 'compiled_programs.dart';
import 'files.dart';

/// The three hooks of the plugin for Codex, by the event Codex runs each
/// for and the event the launcher hands the plugin's program.
enum CodexHook {
  /// The hook at session start.
  sessionStart('SessionStart', 'session-start'),

  /// The hook after Codex's edit tool `apply_patch`.
  afterEdit('PostToolUse', 'after-edit'),

  /// The hook at turn end.
  turnEnd('Stop', 'turn-end');

  const CodexHook(this.event, this.launched);

  /// The event of Codex.
  final String event;

  /// The event as the launcher names it to the plugin's program.
  final String launched;
}

/// The root of the agent plugin of this checkout, which the tests only
/// read.
String codexPluginRoot() => pathIn(packageRoot(), '../../plugins/assay-agent');

/// The hooks file for Codex of the plugin at [plugin], the JSON object it
/// holds.
Map<String, Object?> codexHooksFile(String plugin) => switch (jsonDecode(
  File(pathIn(plugin, 'hooks/codex.json')).readAsStringSync(),
)) {
  final Map<String, Object?> file => file,
  final other => fail('The hooks file for Codex is no JSON object: $other'),
};

/// Each hook of the plugin at [plugin] as its hooks file for Codex wires
/// it, one group of one command hook: the matcher of its tools where it
/// has one, and the fields of the command hook.
Map<CodexHook, ({String? matcher, Map<String, Object?> handler})>
codexWiredHooks(String plugin) {
  final hooks = switch (codexHooksFile(plugin)) {
    {'hooks': final Map<String, Object?> hooks} => hooks,
    final other => fail('The hooks file for Codex holds no hooks: $other'),
  };
  return {
    for (final hook in CodexHook.values)
      hook: switch (hooks[hook.event]) {
        [
          {'hooks': [final Map<String, Object?> handler]} &&
              final Map<String, Object?> group,
        ] =>
          (matcher: group['matcher'] as String?, handler: handler),
        final other => fail(
          'The hooks file for Codex wires ${hook.event} as $other.',
        ),
      },
  };
}

/// The command on macOS and Linux of [hook] of the plugin at [plugin], as
/// its hooks file for Codex holds it.
String codexWiredCommand(String plugin, CodexHook hook) =>
    switch (codexWiredHooks(plugin)[hook]?.handler['command']) {
      final String command => command,
      final other => fail('The hook ${hook.event} has the command $other.'),
    };

/// The variables Codex gives a hook of the plugin at [plugin] whose data
/// directory is [data]: its root and its data directory, by Codex's names
/// and by Claude Code's.
Map<String, String> codexPluginVariables(String plugin, String data) => {
  'PLUGIN_ROOT': plugin,
  'PLUGIN_DATA': data,
  'CLAUDE_PLUGIN_ROOT': plugin,
  'CLAUDE_PLUGIN_DATA': data,
};

/// [command] as Codex runs it for a hook of a plugin with [variables]: the
/// value of each in place of its name in `${…}` in the text.
String codexCommandLine(String command, Map<String, String> variables) =>
    variables.entries.fold(
      command,
      (text, variable) =>
          text.replaceAll('\${${variable.key}}', variable.value),
    );
