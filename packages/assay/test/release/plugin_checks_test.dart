import 'dart:convert';
import 'package:test/test.dart';

// The release checks are scripts of the workspace and in no package, so
// what they are built of is reached by its path.
import '../../../../tool/release/plugin_checks.dart';
import '../../../../tool/release/plugin_versions.dart';

/// A hook of [event] as the hooks file holds it, after [matcher] where it
/// is given.
List<Object?> _hook(String event, {String? matcher}) => [
  {
    'matcher': ?matcher,
    'hooks': [
      {'type': 'command', 'command': hookCommand(event)},
    ],
  },
];

/// A manifest, a hooks file and a marketplace file that are right.
({
  Map<String, Object?> manifest,
  Map<String, Object?> hooks,
  Map<String, Object?> marketplace,
})
_plugin() => (
  manifest: {
    'name': 'assay-agent',
    'version': '0.1.0-dev.1',
    'hooks': './hooks/claude-code.json',
    'userConfig': {
      'assay_command': {'type': 'string', 'required': false},
    },
  },
  hooks: {
    'hooks': {
      'SessionStart': _hook('session-start'),
      'PostToolUse': _hook('after-edit', matcher: 'Edit|Write'),
      'Stop': _hook('turn-end'),
    },
  },
  marketplace: {
    'name': 'assay',
    'plugins': [
      {'name': 'assay-agent', 'source': './plugins/assay-agent'},
    ],
  },
);

List<String> _manifestProblemsOf({
  Map<String, Object?>? manifest,
  Map<String, Object?>? hooks,
  Map<String, Object?>? marketplace,
}) {
  final plugin = _plugin();
  return pluginManifestProblems(
    manifest: manifest ?? plugin.manifest,
    hooks: hooks ?? plugin.hooks,
    marketplace: marketplace ?? plugin.marketplace,
  );
}

const _entry = "const String agentVersion = '0.1.0-dev.1';\n";

const Map<Object?, Object?> _pubspec = {
  'name': 'assay_agent',
  'version': '0.1.0-dev.1',
  'publish_to': 'none',
  'environment': {'sdk': '^3.11.0'},
};

const _files = {
  '.claude-plugin/plugin.json': [0x7B, 0x7D],
  'scripts/run.sh': [0x23, 0x21],
};

void main() {
  group('the check of the manifests of the agent plugin', () {
    test('passes a manifest, hooks and a marketplace that agree', () {
      expect(_manifestProblemsOf(), isEmpty);
    });

    test('fails a file that is missing or no JSON object', () {
      expect(
        pluginManifestProblems(manifest: null, hooks: [], marketplace: 'x'),
        [
          'plugins/assay-agent/.claude-plugin/plugin.json is missing or no '
              'JSON object.',
          '.claude-plugin/marketplace.json is missing or no JSON object.',
          'plugins/assay-agent/hooks/claude-code.json is missing or no JSON '
              'object.',
        ],
      );
      expect(jsonOrNull('{"a": '), isNull);
      expect(jsonOrNull(null), isNull);
    });

    test('fails names that do not agree, a version that is not one and a '
        'manifest without the hooks or the setting', () {
      final manifest = {
        ..._plugin().manifest,
        'name': 'assay',
        'version': 'next',
        'hooks': './hooks.json',
        'userConfig': <String, Object?>{},
      };

      expect(_manifestProblemsOf(manifest: manifest), [
        'The manifest names the plugin `assay`, and not `assay-agent`.',
        'The manifest has no version of the form 0.1.0-dev.1: `next`.',
        'The manifest names the hooks `./hooks.json`, and not '
            '`./hooks/claude-code.json`.',
        'The manifest has no setting `assay_command` of type string.',
      ]);
    });

    test('fails a marketplace that lists the plugin from elsewhere, at '
        'another version, or not at all', () {
      expect(
        _manifestProblemsOf(
          marketplace: {
            'name': 'assay',
            'plugins': [
              {
                'name': 'assay-agent',
                'source': './assay-agent',
                'version': '0.1.0-dev',
              },
            ],
          },
        ),
        [
          'The marketplace takes the plugin from `./assay-agent`, and not '
              'from `./plugins/assay-agent`.',
          'The marketplace lists the plugin at `0.1.0-dev`, and its manifest '
              'is at 0.1.0-dev.1.',
        ],
      );
      expect(
        _manifestProblemsOf(marketplace: {'name': 'tools', 'plugins': []}),
        [
          'The marketplace is named `tools`, and not `assay`.',
          'The marketplace lists the plugin assay-agent 0 times, and not '
              'once.',
        ],
      );
    });

    test('fails a hook with another command, matcher or form, a missing '
        'hook and a hook the plugin does not answer', () {
      final hooks = {
        'hooks': {
          'SessionStart': [
            {
              'hooks': [
                {'type': 'command', 'command': 'assay-agent session-start'},
              ],
            },
          ],
          'PostToolUse': _hook('after-edit', matcher: 'Edit'),
          'UserPromptSubmit': _hook('turn-end'),
        },
      };

      expect(_manifestProblemsOf(hooks: hooks), [
        'The hooks file has a hook of `UserPromptSubmit`, which the plugin '
            'does not answer.',
        'The hooks file does not hold the one hook of SessionStart with the '
            'command `${hookCommand('session-start')}`.',
        'The hooks file does not hold the one hook of PostToolUse after '
            'Edit|Write with the command `${hookCommand('after-edit')}`.',
        'The hooks file does not hold the one hook of Stop with the command '
            '`${hookCommand('turn-end')}`.',
      ]);
    });

    test('takes the hook command of the form that sh and PowerShell both '
        'read', () {
      expect(
        hookCommand('turn-end'),
        r'exec sh "${CLAUDE_PLUGIN_ROOT}/scripts/run.sh" claude-code '
        'turn-end; powershell -NoProfile -ExecutionPolicy Bypass -File '
        r'"${CLAUDE_PLUGIN_ROOT}/scripts/run.ps1" claude-code turn-end; '
        r'exit $LASTEXITCODE',
      );
    });
  });

  group('the check of the package of the agent plugin', () {
    List<String> problemsOf({
      Map<Object?, Object?> pubspec = _pubspec,
      String? entry = _entry,
      List<String> members = const ['packages/assay'],
    }) => pluginPackageProblems(
      pubspec: pubspec,
      entry: entry,
      version: '0.1.0-dev.1',
      workspaceMembers: members,
    );

    test('passes a package with no dependency, never published, in no '
        'workspace, at the version of the manifest', () {
      expect(problemsOf(), isEmpty);
    });

    test('fails a dependency of any kind, a package that can be published '
        'and one in the workspace', () {
      expect(
        problemsOf(
          pubspec: {
            ..._pubspec,
            'dependencies': {'path': '^1.9.0'},
            'dev_dependencies': {'test': '^1.25.0'},
            'publish_to': null,
            'resolution': 'workspace',
          },
        ),
        [
          'The package of the plugin has the section `dependencies`.',
          'The package of the plugin has the section `dev_dependencies`.',
          'The package of the plugin does not carry `publish_to: none`.',
          'The package of the plugin is in the pub workspace.',
        ],
      );
      expect(problemsOf(members: ['plugins/assay-agent/dart']), [
        'The package of the plugin is in the pub workspace.',
      ]);
    });

    test('fails a package or a program at another version than the '
        'manifest', () {
      expect(
        problemsOf(
          pubspec: {..._pubspec, 'version': '0.1.0-dev'},
          entry: "const String agentVersion = '0.1.0-dev';\n",
        ),
        [
          'The package of the plugin is at `0.1.0-dev`, and its manifest at '
              '0.1.0-dev.1.',
          'The program of the plugin prints the version `0.1.0-dev`, and its '
              'manifest is at 0.1.0-dev.1.',
        ],
      );
    });
  });

  group('the check of the version of the agent plugin', () {
    final digest = pluginDigest(_files);

    test('passes a record of the version and of the digest of the files '
        'now', () {
      expect(
        pluginVersionProblems(
          version: '0.1.0-dev.1',
          digest: digest,
          recorded: versionDigestText('0.1.0-dev.1', digest),
        ),
        isEmpty,
      );
    });

    test('fails files that changed under the version recorded, and says to '
        'raise it', () {
      final changed = pluginDigest({..._files, 'README.md': utf8.encode('#')});

      expect(
        pluginVersionProblems(
          version: '0.1.0-dev.1',
          digest: changed,
          recorded: versionDigestText('0.1.0-dev.1', digest),
        ),
        [
          'The files of the plugin changed since version 0.1.0-dev.1 was '
              'recorded, and Claude Code refreshes an installed plugin only '
              'when its version changes: raise the version and record the new '
              'digest with `dart tool/plugin_version.dart --bump <version>`.',
        ],
      );
    });

    test('fails a version raised by hand without its record, and a missing '
        'record', () {
      expect(
        pluginVersionProblems(
          version: '0.1.0-dev.2',
          digest: digest,
          recorded: versionDigestText('0.1.0-dev.1', digest),
        ),
        [
          'plugins/assay-agent/.version-digest records the version '
              '0.1.0-dev.1, and the manifest is at 0.1.0-dev.2: run `dart '
              'tool/plugin_version.dart --bump <version>`.',
        ],
      );
      expect(
        pluginVersionProblems(
          version: '0.1.0-dev.1',
          digest: digest,
          recorded: null,
        ),
        [
          'plugins/assay-agent/.version-digest records no version and '
              'digest: run `dart tool/plugin_version.dart --bump <version>`.',
        ],
      );
    });

    test('takes a digest of the paths and the contents, whatever the order, '
        'that tells files apart that run together', () {
      expect(pluginDigest(_files), matches(RegExp(r'^[0-9a-f]{64}$')));
      expect(
        pluginDigest(Map.fromEntries(_files.entries.toList().reversed)),
        digest,
      );
      expect(
        pluginDigest({
          'a': [0x62],
          'c': <int>[],
        }),
        isNot(pluginDigest({'a': <int>[], 'bc': <int>[]})),
      );
      expect(recordedVersion(versionDigestText('1.0.0', digest)), (
        version: '1.0.0',
        digest: digest,
      ));
      expect(recordedVersion('1.0.0\n'), isNull);
    });
  });

  group('the check of the shell scripts and the launchers', () {
    const sh = 'plugins/assay-agent/scripts/run.sh';
    const ps1 = 'plugins/assay-agent/scripts/run.ps1';

    test('passes scripts with line feeds that git keeps so', () {
      expect(
        scriptProblems(
          {
            sh: utf8.encode('#!/bin/sh\nset -u\n'),
            ps1: utf8.encode("\$a = 'b'\n"),
          },
          lineEndings: {sh: 'lf', ps1: 'lf'},
        ),
        isEmpty,
      );
    });

    test('fails a launcher with a carriage return, one git does not keep '
        'with line feeds, and a PowerShell launcher that is not ASCII', () {
      expect(
        scriptProblems(
          {
            sh: utf8.encode('#!/bin/sh\r\nset -u\r\n'),
            ps1: utf8.encode('# caf\u00e9\n'),
          },
          lineEndings: {sh: 'lf'},
        ),
        [
          '$sh holds a carriage return, and a shell takes it as part of a '
              'command: write it with line feeds.',
          '`.gitattributes` does not keep $ps1 with line feeds (eol=lf), so '
              'a checkout on Windows writes it with CRLF.',
          '$ps1 holds a character that is not ASCII, which Windows '
              'PowerShell 5.1 reads in the code page of the system.',
        ],
      );
    });

    test('takes a file as a shell script by its extension or by the shell '
        'its first line names', () {
      expect(isShellScript('tool/x.sh', ''), isTrue);
      expect(isShellScript('tool/x', '#!/usr/bin/env bash'), isTrue);
      expect(isShellScript('tool/x', '#!/bin/sh'), isTrue);
      expect(isShellScript('bin/x.dart', '#!/usr/bin/env dart'), isFalse);
      expect(isShellScript('README.md', '# sh'), isFalse);
    });
  });

  group('the raise of the version of the agent plugin', () {
    test('orders semantic versions, a pre-release before its release', () {
      const ordered = [
        '0.1.0-dev.2',
        '0.1.0-dev.3',
        '0.1.0-dev.10',
        '0.1.0-rc',
        '0.1.0',
        '0.1.1',
        '0.2.0',
        '1.0.0',
      ];
      for (final (index, version) in ordered.indexed) {
        for (final (other, otherVersion) in ordered.indexed) {
          expect(
            compareVersions(version, otherVersion).sign,
            index.compareTo(other).sign,
            reason: '$version and $otherVersion',
          );
        }
      }
    });

    test('raises to a greater version, and refuses the same, a lower and '
        'one that is not semantic', () {
      expect(bumpRefusal('0.1.0-dev.3', current: '0.1.0-dev.2'), isNull);
      expect(bumpRefusal('0.1.0', current: null), isNull);
      for (final version in ['0.1.0-dev.2', '0.1.0-dev.1', '0.0.9']) {
        expect(
          bumpRefusal(version, current: '0.1.0-dev.2'),
          'The plugin is at 0.1.0-dev.2, and $version is not greater: a '
          'version that was released is not released again with other '
          'files.',
        );
      }
      expect(
        bumpRefusal('next', current: '0.1.0-dev.2'),
        '`next` is not a semantic version, such as 0.1.0-dev.2.',
      );
    });
  });
}
