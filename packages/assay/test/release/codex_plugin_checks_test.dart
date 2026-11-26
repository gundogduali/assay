import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:test/test.dart';

// The release checks are scripts of the workspace and in no package, so
// what they are built of is reached by its path.
import '../../../../tool/release/codex_plugin_checks.dart';
import '../../../../tool/release/codex_release_checks.dart';
import '../../../../tool/release/outcome.dart';
import '../../../../tool/release/release_checks.dart';

/// A hook of Codex for [event] as the hooks file for Codex holds it, after
/// [matcher] where it is given, with [status] as what Codex shows while it
/// runs where it is given.
List<Object?> _hook(String event, {String? matcher, String? status}) => [
  {
    'matcher': ?matcher,
    'hooks': [
      {
        'type': 'command',
        'command': codexHookCommand(event),
        'commandWindows': codexHookCommandWindows(event),
        'statusMessage': ?status,
      },
    ],
  },
];

/// Codex's manifest, hooks file and marketplace file that are right.
({
  Map<String, Object?> manifest,
  Map<String, Object?> hooks,
  Map<String, Object?> marketplace,
})
_plugin() => (
  manifest: {
    'name': 'assay-agent',
    'version': '0.1.0-dev.1',
    'description': 'Runs the gate of assay.',
    'hooks': './hooks/codex.json',
  },
  hooks: {
    'description': 'The hooks of the assay agent plugin for Codex.',
    'hooks': {
      'SessionStart': _hook('session-start'),
      'PostToolUse': _hook('after-edit', matcher: 'apply_patch'),
      'Stop': _hook('turn-end', status: 'assay: judging the change'),
    },
  },
  marketplace: {
    'name': 'assay',
    'plugins': [
      {
        'name': 'assay-agent',
        'source': {'source': 'local', 'path': './plugins/assay-agent'},
        'policy': {'installation': 'AVAILABLE', 'authentication': 'ON_INSTALL'},
        'category': 'Coding',
      },
    ],
  },
);

List<String> _problemsOf({
  Map<String, Object?>? manifest,
  Map<String, Object?>? hooks,
  Map<String, Object?>? marketplace,
}) {
  final plugin = _plugin();
  return codexManifestProblems(
    manifest: manifest ?? plugin.manifest,
    hooks: hooks ?? plugin.hooks,
    marketplace: marketplace ?? plugin.marketplace,
    version: '0.1.0-dev.1',
  );
}

/// Runs git with [arguments] in [root], and fails the test where it fails.
void _git(String root, List<String> arguments) {
  final run = Process.runSync('git', arguments, workingDirectory: root);
  expect(run.exitCode, 0, reason: '${run.stderr}');
}

void main() {
  group("the check of Codex's manifest, hooks and marketplace", () {
    test("passes files that agree with each other and with Claude Code's "
        'manifest', () {
      expect(_problemsOf(), isEmpty);
    });

    test('fails a file that is missing or no JSON object', () {
      expect(
        codexManifestProblems(
          manifest: null,
          hooks: [],
          marketplace: 'x',
          version: '0.1.0-dev.1',
        ),
        [
          'plugins/assay-agent/.codex-plugin/plugin.json is missing or no '
              'JSON object.',
          '.agents/plugins/marketplace.json is missing or no JSON object.',
          'plugins/assay-agent/hooks/codex.json is missing or no JSON '
              'object.',
        ],
      );
    });

    test('fails a manifest of another name, at another version than Claude '
        "Code's, or that names other hooks", () {
      final manifest = {
        ..._plugin().manifest,
        'name': 'assay',
        'version': '0.1.0-dev.2',
        'hooks': './hooks/claude-code.json',
      };

      expect(_problemsOf(manifest: manifest), [
        "Codex's manifest names the plugin `assay`, and not `assay-agent`.",
        "Codex's manifest is at `0.1.0-dev.2`, and Claude Code's at "
            '0.1.0-dev.1: the plugin carries one version for both agents.',
        "Codex's manifest names the hooks `./hooks/claude-code.json`, and "
            'not `./hooks/codex.json`.',
      ]);
      expect(
        _problemsOf(manifest: {..._plugin().manifest}..remove('version')),
        [
          "Codex's manifest is at `null`, and Claude Code's at 0.1.0-dev.1: "
              'the plugin carries one version for both agents.',
        ],
      );
    });

    test('fails a marketplace of another name, one that lists the plugin '
        'from elsewhere or as not available, or not once', () {
      Map<String, Object?> listing(Map<String, Object?> entry) => {
        'name': 'assay',
        'plugins': [
          {'name': 'assay-agent', ...entry},
        ],
      };

      expect(
        _problemsOf(
          marketplace: listing({
            'source': {'source': 'local', 'path': './assay-agent'},
            'policy': {'installation': 'NOT_AVAILABLE'},
          }),
        ),
        [
          "Codex's marketplace takes the plugin from "
              '`{"source":"local","path":"./assay-agent"}`, and not from the '
              'local path `./plugins/assay-agent`.',
          "Codex's marketplace lists the plugin as not available, so that "
              'Codex refuses to install it.',
        ],
      );
      expect(
        _problemsOf(
          marketplace: listing({
            'source': {'source': 'url', 'url': 'https://example.com/x.git'},
          }),
        ),
        [
          "Codex's marketplace takes the plugin from "
              '`{"source":"url","url":"https://example.com/x.git"}`, and not '
              'from the local path `./plugins/assay-agent`.',
        ],
      );
      expect(
        _problemsOf(marketplace: listing({'source': './plugins/assay-agent'})),
        isEmpty,
      );
      expect(_problemsOf(marketplace: {'name': 'tools', 'plugins': []}), [
        "Codex's marketplace is named `tools`, and not `assay`.",
        "Codex's marketplace lists the plugin assay-agent 0 times, and not "
            'once.',
      ]);
    });

    test('fails a field Codex refuses the whole hooks file for, a hook of '
        'another command, Windows command, status, matcher or form, a '
        'missing hook and a hook the plugin does not answer', () {
      final hooks = {
        'version': 1,
        'hooks': {
          'SessionStart': [
            {
              'hooks': [
                {
                  'type': 'command',
                  'command': codexHookCommand('session-start'),
                  'commandWindows': codexHookCommandWindows('session-start'),
                  'timeout': 30,
                },
              ],
            },
          ],
          'PostToolUse': _hook('after-edit', matcher: 'Edit|Write'),
          'Stop': [
            {
              'hooks': [
                {
                  'type': 'command',
                  'command': codexHookCommand('turn-end'),
                  'commandWindows': codexHookCommandWindows('turn-end'),
                },
              ],
            },
          ],
          'UserPromptSubmit': _hook('turn-end'),
        },
      };

      expect(_problemsOf(hooks: hooks), [
        "Codex's hooks file has the field `version`, for which Codex "
            'refuses the whole file.',
        "Codex's hooks file has a hook of `UserPromptSubmit`, which the "
            'plugin does not answer.',
        "Codex's hooks file does not hold the one hook of SessionStart, "
            'with the command `${codexHookCommand('session-start')}`, on '
            'Windows `${codexHookCommandWindows('session-start')}`, and '
            'nothing else.',
        "Codex's hooks file does not hold the one hook of PostToolUse after "
            'apply_patch, with the command '
            '`${codexHookCommand('after-edit')}`, on Windows '
            '`${codexHookCommandWindows('after-edit')}`, and nothing else.',
        "Codex's hooks file does not hold the one hook of Stop, with the "
            'command `${codexHookCommand('turn-end')}`, on Windows '
            '`${codexHookCommandWindows('turn-end')}`, the status '
            '`assay: judging the change`, and nothing else.',
      ]);
      expect(
        _problemsOf(hooks: {..._plugin().hooks}..remove('description')),
        isEmpty,
        reason: 'a hooks file without a description',
      );
    });

    test('takes the commands that the POSIX launcher and the PowerShell '
        'launcher run with the agent codex, from the root Codex writes in '
        'place of PLUGIN_ROOT', () {
      expect(
        codexHookCommand('turn-end'),
        r'exec sh "${PLUGIN_ROOT}/scripts/run.sh" codex turn-end',
      );
      expect(
        codexHookCommandWindows('turn-end'),
        'powershell -NoProfile -ExecutionPolicy Bypass -File '
        r'"${PLUGIN_ROOT}\scripts\run.ps1" codex turn-end',
      );
      expect(codexHookEvents.keys, ['SessionStart', 'PostToolUse', 'Stop']);
    });
  });

  group('the check of the symbolic links of the agent plugin', () {
    late Directory repository;

    setUp(() {
      repository = Directory.systemTemp.createTempSync('assay_plugin_links_');
      _git(repository.path, ['init', '--quiet']);
      final scripts = Directory(
        p.join(repository.path, 'plugins', 'assay-agent', 'scripts'),
      )..createSync(recursive: true);
      File(p.join(scripts.path, 'run.sh')).writeAsStringSync('#!/bin/sh\n');
      File(p.join(repository.path, 'README.md')).writeAsStringSync('# x\n');
    });

    tearDown(() => repository.deleteSync(recursive: true));

    test('passes a plugin of files alone, and a link outside it', () {
      Link(p.join(repository.path, 'readme')).createSync('README.md');
      _git(repository.path, ['add', '.']);

      final outcome = pluginLinks(Repository(repository.path));

      expect(outcome.verdict, Verdict.passed);
    });

    test('fails a link in the plugin that git tracks, one it would add and '
        'one to a directory or to nothing, each by its path', () {
      final plugin = p.join(repository.path, 'plugins', 'assay-agent');
      Link(p.join(plugin, 'run')).createSync('scripts/run.sh');
      _git(repository.path, ['add', '.']);
      Link(p.join(plugin, 'scripts', 'again.sh')).createSync('run.sh');
      Link(p.join(plugin, 'all')).createSync('scripts');
      Link(p.join(plugin, 'gone')).createSync('nothing');

      final outcome = pluginLinks(Repository(repository.path));

      expect(outcome.verdict, Verdict.failed);
      expect(outcome.lines, [
        for (final link in ['all', 'gone', 'run', 'scripts/again.sh'])
          'plugins/assay-agent/$link is a symbolic link, and Codex runs no '
              'hook of a plugin that holds one: it trusts the hooks of an '
              'installed plugin by a digest of all its files, which refuses '
              'a link.',
      ]);
    });
  });
}
