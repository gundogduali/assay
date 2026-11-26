/// The wiring of the agent plugin for Codex, read as Codex reads it: the
/// manifest Codex reads first, the hooks file it names, and the three
/// hooks in it, each to a launcher of the plugin with the agent `codex`
/// and its event, on macOS and Linux and on Windows.
library;

import 'dart:convert';
import 'dart:io';

import 'package:test/test.dart';

import '../support/codex_wiring.dart';
import '../support/files.dart';

/// The command of the hook for [event] on macOS and Linux, as Codex reads
/// it before it writes the plugin's root in place of `${PLUGIN_ROOT}`.
String _launched(String event) =>
    r'exec sh "${PLUGIN_ROOT}/scripts/run.sh" codex '
    '$event';

/// The command of the hook for [event] on Windows, which Codex runs with
/// cmd.exe in place of the other.
String _launchedOnWindows(String event) =>
    'powershell -NoProfile -ExecutionPolicy Bypass -File '
    r'"${PLUGIN_ROOT}\scripts\run.ps1" codex '
    '$event';

/// The command hook of [event], with [status] as what Codex shows the
/// person while it runs where it is given.
Map<String, Object?> _handler(String event, {String? status}) => {
  'type': 'command',
  'command': _launched(event),
  'commandWindows': _launchedOnWindows(event),
  'statusMessage': ?status,
};

void main() {
  final plugin = codexPluginRoot();

  test("Codex's manifest of the plugin, which it reads before Claude "
      "Code's, names the hooks file for Codex, at the version of the "
      'program', () {
    final manifest = jsonDecode(
      File(pathIn(plugin, '.codex-plugin/plugin.json')).readAsStringSync(),
    );

    expect(manifest, containsPair('name', 'assay-agent'));
    expect(manifest, containsPair('hooks', './hooks/codex.json'));
    expect(manifest, containsPair('version', agentVersionOf(plugin)));
  });

  test('the hooks file for Codex wires the three hooks, each to the POSIX '
      'launcher in the root of the plugin with the agent codex and its '
      'event and on Windows to the PowerShell launcher, the hook after an '
      'edit to the tool apply_patch alone and the hook at turn end with '
      'what Codex shows while the gate runs', () {
    final wired = codexWiredHooks(plugin);

    expect(
      {
        for (final MapEntry(key: hook, value: (:matcher, :handler))
            in wired.entries)
          hook: {'matcher': matcher, 'handler': handler},
      },
      {
        CodexHook.sessionStart: {
          'matcher': null,
          'handler': _handler('session-start'),
        },
        CodexHook.afterEdit: {
          'matcher': 'apply_patch',
          'handler': _handler('after-edit'),
        },
        CodexHook.turnEnd: {
          'matcher': null,
          'handler': _handler('turn-end', status: 'assay: judging the change'),
        },
      },
    );
  });

  test('the hooks file for Codex holds no field Codex refuses the whole '
      'file for, and no hook of an event the plugin does not answer', () {
    final file = codexHooksFile(plugin);

    expect(file.keys.toSet().difference({'description', 'hooks'}), isEmpty);
    expect(
      file['hooks'],
      isA<Map<String, Object?>>().having((hooks) => hooks.keys, 'events', [
        for (final hook in CodexHook.values) hook.event,
      ]),
    );
  });

  test('a command of the hooks file runs the launcher at the root Codex '
      'writes in place of PLUGIN_ROOT', () {
    const root = '/Users/someone/.codex/plugins/cache/assay/assay-agent/1';

    expect(
      codexCommandLine(
        codexWiredCommand(plugin, CodexHook.turnEnd),
        codexPluginVariables(root, '/data'),
      ),
      'exec sh "$root/scripts/run.sh" codex turn-end',
    );
  });
}
