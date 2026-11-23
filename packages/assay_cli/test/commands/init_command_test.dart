/// The command `init` on projects in temporary directories: what it writes
/// into the options file and into the settings of Claude Code, what it
/// prints, and what it leaves as it is. What the two merges give for each
/// form of a file is in `test/init/`.
library;

import 'dart:convert';
import 'dart:io';

import 'package:assay_cli/assay_cli.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

import '../support/console_text.dart';
import '../support/gate_runs.dart';
import '../support/json_values.dart';
import '../support/standard_analysis.dart';
import '../support/temporary_project.dart';
import '../support/throwaway_repository.dart';

/// The pubspec of a project that has `assay_lints` as its one development
/// dependency, and neither `assay` nor `assay_cli`.
const _pubspec = '''
name: temporary_project
environment:
  sdk: ^3.11.0
dev_dependencies:
  assay_lints: ^0.1.0
''';

const _options = 'analysis_options.yaml';
const _shared = '.claude/settings.json';
const _local = '.claude/settings.local.json';

const _withAgent = ['--agent', 'claude-code'];

/// The three hooks as the settings hold them when nothing else is there.
const _threeHooks = r'''
{
  "hooks": {
    "SessionStart": [
      {
        "hooks": [
          {
            "type": "command",
            "command": "cd \"$CLAUDE_PROJECT_DIR\" && assay session start --agent claude-code"
          }
        ]
      }
    ],
    "PostToolUse": [
      {
        "matcher": "Edit|Write",
        "hooks": [
          {
            "type": "command",
            "command": "cd \"$CLAUDE_PROJECT_DIR\" && assay ledger record --agent claude-code"
          }
        ]
      }
    ],
    "Stop": [
      {
        "hooks": [
          {
            "type": "command",
            "command": "cd \"$CLAUDE_PROJECT_DIR\" && assay gate --agent claude-code"
          }
        ]
      }
    ]
  }
}
''';

/// What `init` prints of the three hooks it added.
const _threeHooksAdded = r'''
  + The hook at session start:
      cd "$CLAUDE_PROJECT_DIR" && assay session start --agent claude-code
  + The hook after each edit:
      cd "$CLAUDE_PROJECT_DIR" && assay ledger record --agent claude-code
  + The hook at turn end:
      cd "$CLAUDE_PROJECT_DIR" && assay gate --agent claude-code''';

/// A project with a pubspec and [files], which has the `assay_lints`
/// package among its packages.
Future<String> _project([Map<String, String> files = const {}]) =>
    temporaryProject({'pubspec.yaml': _pubspec, ...files});

/// An environment in which the directory of activated programs is on the
/// PATH.
const _onPath = {
  'HOME': '/home/someone',
  'PATH': '/usr/bin:/home/someone/.pub-cache/bin:/bin',
};

typedef _Run = ({int exitCode, String out, String err});

/// Runs `init` with [arguments] in the project at [root].
Future<_Run> _init(
  String root, [
  List<String> arguments = const [],
  Map<String, String> environment = _onPath,
]) async {
  final out = StringBuffer();
  final err = StringBuffer();
  final exitCode = await runAssay(
    ['init', ...arguments],
    CommandEnvironment(
      workingDirectory: root,
      out: out,
      err: err,
      variables: environment,
    ),
  );
  return (exitCode: exitCode, out: '$out', err: '$err');
}

String _read(String root, String file) =>
    File(p.joinAll([root, ...p.posix.split(file)])).readAsStringSync();

bool _exists(String root, String file) =>
    File(p.joinAll([root, ...p.posix.split(file)])).existsSync();

/// Every file of the project at [root] that is the project's own, with
/// what it holds.
Map<String, String> _filesOf(String root) =>
    filesBelow(root, isLeftOut: (path) => path.startsWith('.dart_tool/'));

void main() {
  group('init, in a project with no options file,', () {
    test('creates the file with the line that includes the recommended '
        'preset, says so, and exits with 0', () async {
      final root = await _project();

      final run = await _init(root);

      expect(run.exitCode, 0);
      expect(run.err, isEmpty);
      expect(
        _read(root, _options),
        'include: package:assay_lints/recommended.yaml\n',
      );
      expect(run.out, '''
assay init

analysis_options.yaml  [created]
  + Its `include:` names `package:assay_lints/recommended.yaml`: the project
    adopts the preset recommended.

ok 1 file changed.
''');
    });

    test('creates nothing else: no settings of an agent, and no change to '
        'the pubspec', () async {
      final root = await _project();

      await _init(root);

      expect(_filesOf(root).keys, unorderedEquals(['pubspec.yaml', _options]));
      expect(_read(root, 'pubspec.yaml'), _pubspec);
    });

    test('adopts the preset that --preset names: after `init --preset '
        'core`, in a project whose one development dependency is '
        'assay_lints, config shows core as the adopted preset and no '
        'configuration error', () async {
      final root = await _project();

      final run = await _init(root, ['--preset', 'core']);
      final config = await runProgram(root, ['config']);

      expect(run.exitCode, 0);
      expect(_read(root, _options), 'include: package:assay_lints/core.yaml\n');
      expect(config.exitCode, 0);
      expect(config.out, contains('\n  Preset    core\n'));
      expect(config.out, contains('\nok No configuration errors\n'));
      expect(config.err, isEmpty);
    });

    test('adopts strict as well', () async {
      final root = await _project();

      await _init(root, ['--preset', 'strict']);

      expect(
        _read(root, _options),
        'include: package:assay_lints/strict.yaml\n',
      );
    });

    test('reports no change when it is run a second time, and changes no '
        'file', () async {
      final root = await _project();
      await _init(root, _withAgent);
      final before = _filesOf(root);

      final again = await _init(root, _withAgent);

      expect(again.exitCode, 0);
      expect(_filesOf(root), before);
      expect(again.out, '''
assay init

analysis_options.yaml  [no change]
  = It includes `package:assay_lints/recommended.yaml` already.

.claude/settings.json  [no change]
  = The hook at session start is there already.
  = The hook after each edit is there already.
  = The hook at turn end is there already.

ok Nothing to change.
''');
    });
  });

  group('init, in a project with an options file,', () {
    test('adds the preset to the files the options file includes already, '
        'and keeps its comments and the order of everything else', () async {
      final root = await _project({
        _options: '''
# What the team agreed on.
include: package:team_options/options.yaml

analyzer:
  exclude:
    - lib/generated/**  # written by a tool
''',
      });

      final run = await _init(root);

      expect(run.exitCode, 0);
      expect(_read(root, _options), '''
# What the team agreed on.
include:
  - package:team_options/options.yaml
  - package:assay_lints/recommended.yaml

analyzer:
  exclude:
    - lib/generated/**  # written by a tool
''');
      expect(run.out, contains('analysis_options.yaml  [changed]\n'));
    });

    test('puts the preset in the place of another preset of assay, and '
        'says which one it replaced', () async {
      final root = await _project({
        _options: 'include: package:assay_lints/core.yaml\n',
      });

      final run = await _init(root, ['--preset', 'strict']);

      expect(run.exitCode, 0);
      expect(
        _read(root, _options),
        'include: package:assay_lints/strict.yaml\n',
      );
      expect(run.out, '''
assay init

analysis_options.yaml  [changed]
  + Its `include:` names `package:assay_lints/strict.yaml` in the place of
    `package:assay_lints/core.yaml`: the project adopts the preset strict, and
    no longer core.

ok 1 file changed.
''');
    });

    test('keeps the preset of assay the file includes when no preset is '
        'asked for, with --agent claude-code as well', () async {
      final root = await _project({
        _options: 'include: package:assay_lints/strict.yaml\n',
      });

      final run = await _init(root, _withAgent);

      expect(run.exitCode, 0);
      expect(
        _read(root, _options),
        'include: package:assay_lints/strict.yaml\n',
      );
      expect(
        run.out,
        contains(
          'analysis_options.yaml  [no change]\n'
          '  = It includes `package:assay_lints/strict.yaml` already.\n',
        ),
      );
    });

    test('changes nothing in a file with a plugins.assay entry, explains '
        'that the entry would replace the rule list of the preset, and '
        'exits with 2', () async {
      const options = '''
plugins:
  assay:
    version: 0.1.0-dev
    diagnostics:
      avoid_dynamic: true
''';
      final root = await _project({_options: options});

      final run = await _init(root);

      expect(run.exitCode, 2);
      expect(_read(root, _options), options);
      expect(run.out, '''
assay init

analysis_options.yaml  [not changed]
  x Left as it is: it has a `plugins.assay` entry of its own, which would
    replace the preset's entry whole and with it the list of the rules that are
    on. Remove the entry; a rule is switched off or tuned under the `assay:`
    key.

x 1 file not changed, see above.
''');
    });

    test('never writes a plugins.assay entry', () async {
      for (final preset in ['core', 'recommended', 'strict']) {
        final root = await _project({_options: 'analyzer:\n  exclude: []\n'});

        await _init(root, ['--preset', preset, ..._withAgent]);

        expect(_read(root, _options), isNot(contains('plugins')));
      }
    });

    test('changes nothing in a file that cannot be read as YAML, and says '
        'why', () async {
      const options = 'analyzer:\n  exclude: [lib/**\nlinter: {\n';
      final root = await _project({_options: options});

      final run = await _init(root);

      expect(run.exitCode, 2);
      expect(_read(root, _options), options);
      expect(
        unbroken(run.out),
        contains('x Left as it is: it cannot be read as YAML ('),
      );
    });
  });

  group('init --agent claude-code', () {
    test('writes the three hooks into the shared settings of the project, '
        'each the bare command run from the project directory, and says '
        'so hook by hook', () async {
      final root = await _project();

      final run = await _init(root, _withAgent);

      expect(run.exitCode, 0);
      expect(_read(root, _shared), _threeHooks.trimLeft());
      expect(_exists(root, _local), isFalse);
      expect(run.out, '''
assay init

analysis_options.yaml  [created]
  + Its `include:` names `package:assay_lints/recommended.yaml`: the project
    adopts the preset recommended.

.claude/settings.json  [created]\n$_threeHooksAdded

ok 2 files changed.
''');
    });

    test('writes commands that the program takes as its three hooks: each '
        'reads the hook input of its event and ends with 0', () async {
      final root = await _project({'lib/a.dart': 'int one() => 1;\n'});
      await _init(root, _withAgent);
      final commands = [
        for (final match in RegExp(
          '&& assay ([a-z -]+)"',
        ).allMatches(_read(root, _shared)))
          (match[1] ?? '').split(' '),
      ];
      final inputs = {
        'session': {'hook_event_name': 'SessionStart', 'source': 'startup'},
        'ledger': {
          'hook_event_name': 'PostToolUse',
          'tool_name': 'Write',
          'tool_input': {
            'file_path': p.join(root, 'lib', 'a.dart'),
            'content': 'int one() => 1;\n',
          },
        },
        'gate': {'hook_event_name': 'Stop', 'stop_hook_active': false},
      };

      expect(commands.map((command) => command.first), inputs.keys);
      for (final command in commands) {
        final out = StringBuffer();
        final err = StringBuffer();
        final exitCode = await runAssay(
          command,
          CommandEnvironment(
            workingDirectory: root,
            out: out,
            err: err,
            git: hermeticGit,
            readInput: () async => jsonEncode({
              'session_id': 'abc123',
              'cwd': root,
              ...?inputs[command.first],
            }),
            secondEngine: (rules) => SecondEngine(
              rules: rules,
              run: RecordedRuns(stdout: reportOf(const [])).run,
            ),
          ),
        );

        expect(exitCode, 0, reason: '$command\n$err');
        expect('$out$err', isEmpty, reason: '$command');
      }
    });

    test('keeps the settings and the hooks that are there, and adds its '
        'own', () async {
      const settings = '''
{
  "permissions": {"allow": ["Bash(dart test:*)"]},
  "hooks": {
    "Stop": [
      {"hooks": [{"type": "command", "command": "say done"}]}
    ]
  }
}
''';
      final root = await _project({_shared: settings});

      final run = await _init(root, _withAgent);

      expect(run.exitCode, 0);
      final written = _read(root, _shared);
      expect(
        written,
        startsWith('''
{
  "permissions": {"allow": ["Bash(dart test:*)"]},
  "hooks": {
    "Stop": [
      {"hooks": [{"type": "command", "command": "say done"}]},
      {
'''),
      );
      expect(hooksWiredIn(written), ClaudeCodeHook.values);
      expect(run.out, contains('.claude/settings.json  [changed]\n'));
    });

    test('does not add a hook that is there already, whichever way its '
        'command names the program, and says which it added', () async {
      final settings = jsonEncode({
        'hooks': {
          'Stop': [
            {
              'hooks': [
                {
                  'type': 'command',
                  'command':
                      r'cd "$CLAUDE_PROJECT_DIR" && dart pub global run '
                      'assay_cli:assay gate --agent claude-code',
                },
              ],
            },
          ],
        },
      });
      final root = await _project({_shared: settings});

      final run = await _init(root, _withAgent);

      expect(run.exitCode, 0);
      expect(
        'assay gate'.allMatches(_read(root, _shared)),
        hasLength(1),
        reason: 'The hook at turn end is there once.',
      );
      expect(
        run.out,
        contains(r'''
.claude/settings.json  [changed]
  + The hook at session start:
      cd "$CLAUDE_PROJECT_DIR" && assay session start --agent claude-code
  + The hook after each edit:
      cd "$CLAUDE_PROJECT_DIR" && assay ledger record --agent claude-code
  = The hook at turn end is there already.
'''),
      );
    });

    test('with --local writes the hooks into the settings of one person, '
        'and leaves the shared settings alone', () async {
      const shared = '{\n  "model": "opus"\n}\n';
      final root = await _project({_shared: shared});

      final run = await _init(root, [..._withAgent, '--local']);

      expect(run.exitCode, 0);
      expect(_read(root, _shared), shared);
      expect(_read(root, _local), _threeHooks.trimLeft());
      expect(
        run.out,
        contains('.claude/settings.local.json  [created]\n$_threeHooksAdded\n'),
      );
    });

    test('does not add to the shared settings a hook that the settings of '
        'one person hold already, and says where it was found', () async {
      final root = await _project({_local: _threeHooks});

      final run = await _init(root, _withAgent);

      expect(run.exitCode, 0);
      expect(_exists(root, _shared), isFalse);
      expect(_read(root, _local), _threeHooks);
      expect(
        run.out,
        contains('''
.claude/settings.json  [no change]
  = The hook at session start is in `.claude/settings.local.json` already, and
    was not added here.
  = The hook after each edit is in `.claude/settings.local.json` already, and
    was not added here.
  = The hook at turn end is in `.claude/settings.local.json` already, and was
    not added here.
'''),
      );
    });

    test('with --local does not add a hook that the shared settings hold '
        'already, and adds the ones they lack', () async {
      final shared = jsonDecode(_threeHooks) as Map<String, Object?>;
      jsonObject(shared['hooks']).remove('SessionStart');
      final root = await _project({_shared: jsonEncode(shared)});

      final run = await _init(root, [..._withAgent, '--local']);

      expect(run.exitCode, 0);
      expect(_read(root, _shared), jsonEncode(shared));
      expect(hooksWiredIn(_read(root, _local)), {ClaudeCodeHook.sessionStart});
      expect(
        run.out,
        contains(r'''
.claude/settings.local.json  [created]
  + The hook at session start:
      cd "$CLAUDE_PROJECT_DIR" && assay session start --agent claude-code
  = The hook after each edit is in `.claude/settings.json` already, and was not
    added here.
  = The hook at turn end is in `.claude/settings.json` already, and was not
    added here.
'''),
      );
    });

    test('adds its hook at session start, and says so, beside one that '
        'runs under the matcher `startup` only: that one does not run when '
        'a session is resumed, cleared or compacted', () async {
      final settings = jsonDecode(_threeHooks) as Map<String, Object?>;
      final groups = jsonList(jsonObject(settings['hooks'])['SessionStart']);
      jsonObject(groups.single)['matcher'] = 'startup';
      final root = await _project({_shared: jsonEncode(settings)});

      final run = await _init(root, _withAgent);

      expect(run.exitCode, 0);
      expect(hooksWiredIn(_read(root, _shared)), ClaudeCodeHook.values.toSet());
      expect(
        jsonObject(
          (jsonDecode(_read(root, _shared)) as Map<String, Object?>)['hooks'],
        )['SessionStart'],
        hasLength(2),
      );
      expect(
        run.out,
        contains(r'''
.claude/settings.json  [changed]
  + The hook at session start:
      cd "$CLAUDE_PROJECT_DIR" && assay session start --agent claude-code
  = The hook after each edit is there already.
  = The hook at turn end is there already.
'''),
      );
    });

    test('changes nothing in settings that cannot be read as JSON, says '
        'why, and exits with 2; the options file is written all the '
        'same', () async {
      const settings = '{\n  // our hooks\n  "hooks": {},\n}\n';
      final root = await _project({_shared: settings});

      final run = await _init(root, _withAgent);

      expect(run.exitCode, 2);
      expect(_read(root, _shared), settings);
      expect(
        _read(root, _options),
        'include: package:assay_lints/recommended.yaml\n',
      );
      expect(
        unbroken(run.out),
        allOf(
          contains(
            '.claude/settings.json [not changed] x Left as it is: it cannot '
            'be read as JSON (',
          ),
          contains(
            ' at line 2, column 3). JSON takes no comment and no comma '
            'after a last entry. ',
          ),
          endsWith('x 1 file not changed, see above; 1 file changed. '),
        ),
      );
    });

    test('changes nothing where the other settings file cannot be read, '
        'since the hooks could be there already', () async {
      final root = await _project({_local: '{"hooks": {},}'});

      final run = await _init(root, _withAgent);

      expect(run.exitCode, 2);
      expect(_exists(root, _shared), isFalse);
      expect(
        unbroken(run.out),
        contains(
          '.claude/settings.json [not changed] x Left as it is: whether '
          '`.claude/settings.local.json` wires the hooks already cannot be '
          'told: it cannot be read as JSON (',
        ),
      );
    });

    test('leaves every file byte for byte as it was when it refuses both '
        'the options file and the settings', () async {
      final root = await _project({
        _options: 'plugins:\n  assay:\n    path: ../assay\n',
        _shared: '{"hooks": []}',
        _local: '{}',
        'lib/a.dart': 'int one() => 1;\n',
      });
      final before = _filesOf(root);

      final run = await _init(root, _withAgent);

      expect(run.exitCode, 2);
      expect(_filesOf(root), before);
      expect(run.out, contains('analysis_options.yaml  [not changed]\n'));
      expect(run.out, contains('.claude/settings.json  [not changed]\n'));
      expect(run.out, endsWith('\nx 2 files not changed, see above.\n'));
    });
  });

  group('init, where the directory of activated programs is not on the '
      'PATH it runs with,', () {
    const notOnPath = {'HOME': '/home/someone', 'PATH': '/usr/bin:/bin'};

    test('writes the bare command all the same, says that a hook may not '
        'find it, and prints the other form of the commands and how to '
        'put the directory on the PATH', () async {
      final root = await _project();

      final run = await _init(root, _withAgent, notOnPath);

      expect(run.exitCode, 0);
      expect(_read(root, _shared), _threeHooks.trimLeft());
      expect(
        run.out,
        endsWith(r'''

! The directory of activated programs, `/home/someone/.pub-cache/bin`, is not on
  the PATH this command runs with, so a hook may not find `assay`. Put the
  directory on the PATH that Claude Code is started with, in the profile of your
  shell:
    export PATH="$PATH:/home/someone/.pub-cache/bin"
  Or write the commands of the hooks on this machine with
  `dart pub global run assay_cli:assay` in the place of `assay`, which makes
  them:
    dart pub global run assay_cli:assay session start --agent claude-code
    dart pub global run assay_cli:assay ledger record --agent claude-code
    dart pub global run assay_cli:assay gate --agent claude-code
  `init` writes the bare command only: the shared settings are those of everyone
  who works on the project, and the PATH is that of one machine.

ok 2 files changed.
'''),
      );
    });

    test('looks for the directory where PUB_CACHE says the activated '
        'programs are', () async {
      final root = await _project();

      final moved = await _init(root, _withAgent, {
        ..._onPath,
        'PUB_CACHE': '/opt/pub',
      });
      final found = await _init(root, _withAgent, {
        'HOME': '/home/someone',
        'PUB_CACHE': '/opt/pub',
        'PATH': '/usr/bin:/opt/pub/bin/',
      });

      expect(moved.out, contains('activated programs, `/opt/pub/bin`, is not'));
      expect(found.out, isNot(contains('activated programs')));
    });

    test('says nothing of it when no hooks were asked for', () async {
      final root = await _project();

      final run = await _init(root, const [], notOnPath);

      expect(run.out, isNot(contains('PATH')));
    });
  });

  group('init, in a project that has no assay_lints among its packages,', () {
    test('writes the line all the same, says that the preset cannot be '
        'read until the package is added, prints the command that adds '
        'it, and neither runs it nor edits the pubspec', () async {
      const pubspec = 'name: temporary_project\n';
      final root = await _project({
        'pubspec.yaml': pubspec,
        '.dart_tool/package_config.json':
            '{"configVersion": 2, "packages": []}',
      });

      final run = await _init(root, ['--preset', 'core']);

      expect(run.exitCode, 0);
      expect(_read(root, _options), 'include: package:assay_lints/core.yaml\n');
      expect(_read(root, 'pubspec.yaml'), pubspec);
      expect(_filesOf(root).keys, unorderedEquals(['pubspec.yaml', _options]));
      expect(run.out, '''
assay init

analysis_options.yaml  [created]
  + Its `include:` names `package:assay_lints/core.yaml`: the project adopts the
    preset core.
  ! The preset cannot be read until the project has the package `assay_lints`.
    Add it as a development dependency: `dart pub add dev:assay_lints`, or
    `flutter pub add dev:assay_lints` in a project that uses Flutter.

ok 1 file changed.
''');
    });

    test('says the same on a second run, which changes nothing', () async {
      final root = await _project({
        '.dart_tool/package_config.json':
            '{"configVersion": 2, "packages": []}',
      });
      await _init(root);

      final again = await _init(root);

      expect(again.exitCode, 0);
      expect(again.out, contains('analysis_options.yaml  [no change]\n'));
      expect(again.out, contains('  ! The preset cannot be read until'));
    });
  });

  group('init is used wrongly, exits with 2 and writes no file,', () {
    Future<void> expectUsageError(
      List<String> arguments,
      String message, {
      Map<String, String> files = const {'pubspec.yaml': _pubspec},
    }) async {
      final root = await temporaryProject(files);
      final before = _filesOf(root);

      final run = await _init(root, arguments);

      expect(run.exitCode, 2, reason: '$arguments');
      expect(run.err, startsWith(message), reason: '$arguments');
      expect(run.out, isEmpty);
      expect(_filesOf(root), before);
    }

    test('with a preset that is none of the three', () async {
      await expectUsageError([
        '--preset',
        'loose',
      ], '"loose" is not an allowed value for option "--preset".');
    });

    test('with an agent it has no hooks for: the exit code is the one of '
        'a usage error, since no hook starts this command', () async {
      await expectUsageError([
        '--agent',
        'another-agent',
      ], '"another-agent" is not an allowed value for option "--agent".');
    });

    test('with --local and no agent', () async {
      await expectUsageError(
        ['--local'],
        '`--local` says which settings the hooks of an agent are written '
        'into, and belongs to `--agent`.',
      );
    });

    test('with an argument', () async {
      await expectUsageError([
        'lib',
      ], '`init` takes no argument, and was given `lib`.');
    });

    test('in a directory that is no project root', () async {
      await expectUsageError(
        _withAgent,
        'There is no `pubspec.yaml` in this directory. Run `assay init` '
        'from the root of the project.',
        files: const {},
      );
    });
  });

  group('init, in a file that starts with a byte order mark,', () {
    const mark = [0xEF, 0xBB, 0xBF];

    List<int> bytesOf(String root, String file) =>
        File(p.joinAll([root, ...p.posix.split(file)])).readAsBytesSync();

    Future<String> projectWith(Map<String, String> marked) async {
      final root = await _project();
      for (final MapEntry(key: file, value: text) in marked.entries) {
        File(p.joinAll([root, ...p.posix.split(file)]))
          ..parent.createSync(recursive: true)
          ..writeAsBytesSync([...mark, ...utf8.encode(text)]);
      }
      return root;
    }

    test('keeps the mark in the options file and in the settings, with '
        'every other byte that was not to change', () async {
      final root = await projectWith({
        _options: 'analyzer:\n  exclude: []\n',
        _shared: '{\n  "model": "opus"\n}\n',
      });

      final run = await _init(root, _withAgent);

      expect(run.exitCode, 0, reason: run.out);
      expect(bytesOf(root, _options), [
        ...mark,
        ...utf8.encode(
          'include: package:assay_lints/recommended.yaml\n'
          '\n'
          'analyzer:\n  exclude: []\n',
        ),
      ]);
      expect(bytesOf(root, _shared).take(mark.length), mark);
      expect(
        utf8.decode(bytesOf(root, _shared).skip(mark.length).toList()),
        startsWith('{\n  "model": "opus",\n  "hooks": {\n'),
      );
    });

    test('keeps it in a file that holds nothing else, and changes nothing '
        'in a second run', () async {
      final root = await projectWith({_options: '', _shared: '{}'});

      await _init(root, _withAgent);
      final written = [bytesOf(root, _options), bytesOf(root, _shared)];
      final again = await _init(root, _withAgent);

      expect(written.first, [
        ...mark,
        ...utf8.encode('include: package:assay_lints/recommended.yaml\n'),
      ]);
      expect(written.last.take(mark.length), mark);
      expect(again.out, contains('Nothing to change.'));
      expect([bytesOf(root, _options), bytesOf(root, _shared)], written);
    });

    test('writes none into a file that had none', () async {
      final root = await _project({_options: 'analyzer:\n  exclude: []\n'});

      await _init(root, _withAgent);

      expect(bytesOf(root, _options).first, 'i'.codeUnitAt(0));
      expect(bytesOf(root, _shared).first, '{'.codeUnitAt(0));
    });
  });

  group('init writes a file whole:', () {
    const before = 'analyzer:\n  exclude: []\n';
    const after = 'include: package:assay_lints/recommended.yaml\n\n$before';

    File fileOf(String root, String file) =>
        File(p.joinAll([root, ...p.posix.split(file)]));

    /// The permission bits of [file], as `chmod` names them.
    String modeOf(File file) => (file.statSync().mode & 0xFFF).toRadixString(8);

    List<String> keptBy(String root) {
      final kept = Directory(p.join(root, '.dart_tool', 'assay'));
      return [
        if (kept.existsSync())
          for (final entity in kept.listSync()) p.basename(entity.path),
      ];
    }

    test('the new text takes the place of the old one in one step, so '
        'the old text is never cut short: another name of the file it '
        'was in still holds it, and nothing of the write is left beside '
        'the file or under .dart_tool/assay', () async {
      final root = await _project({_options: before, _shared: '{}'});
      for (final file in [_options, _shared]) {
        final made = Process.runSync('ln', [
          fileOf(root, file).path,
          p.join(root, '${p.basename(file)}.kept'),
        ]);
        expect(made.exitCode, 0, reason: '${made.stderr}');
      }

      final run = await _init(root, _withAgent);

      expect(run.exitCode, 0, reason: run.out);
      expect(_read(root, _options), after);
      expect(_read(root, 'analysis_options.yaml.kept'), before);
      expect(_read(root, _shared), _threeHooks.trimLeft());
      expect(_read(root, 'settings.json.kept'), '{}');
      expect(keptBy(root), isEmpty);
      expect(
        Directory(
          p.join(root, '.claude'),
        ).listSync().map((entity) => p.basename(entity.path)),
        ['settings.json'],
      );
    }, testOn: '!windows');

    test('the file keeps the mode it had', () async {
      final root = await _project({_options: before, _local: '{}'});
      Process.runSync('chmod', ['600', fileOf(root, _local).path]);
      Process.runSync('chmod', ['664', fileOf(root, _options).path]);

      final run = await _init(root, [..._withAgent, '--local']);

      expect(run.exitCode, 0, reason: run.out);
      expect(_read(root, _options), after);
      expect(modeOf(fileOf(root, _local)), '600');
      expect(modeOf(fileOf(root, _options)), '664');
    }, testOn: '!windows');

    test('a file that may not be written is left as it is, with the '
        'reason, though its directory would let it be replaced', () async {
      final root = await _project({_options: before});
      Process.runSync('chmod', ['444', fileOf(root, _options).path]);
      addTearDown(
        () => Process.runSync('chmod', ['644', fileOf(root, _options).path]),
      );

      final run = await _init(root);

      expect(run.exitCode, 2);
      expect(run.out, contains('  x Left as it is: it cannot be written: '));
      expect(_read(root, _options), before);
      expect(modeOf(fileOf(root, _options)), '444');
      expect(keptBy(root), isEmpty);
    }, testOn: '!windows');

    test('a link stays a link, and the file it leads to is written; a '
        'link that leads nowhere has its file created', () async {
      final root = await _project({'shared/options.yaml': before});
      Link(
        fileOf(root, _options).path,
      ).createSync(p.join('shared', 'options.yaml'));
      Directory(p.join(root, '.claude')).createSync();
      Link(
        fileOf(root, _shared).path,
      ).createSync(p.join('..', 'shared', 'settings.json'));

      final run = await _init(root, _withAgent);

      expect(run.exitCode, 0, reason: run.out);
      for (final file in [_options, _shared]) {
        expect(
          FileSystemEntity.isLinkSync(fileOf(root, file).path),
          isTrue,
          reason: file,
        );
      }
      expect(_read(root, 'shared/options.yaml'), after);
      expect(_read(root, 'shared/settings.json'), _threeHooks.trimLeft());
    }, testOn: '!windows');

    test(
      'where the new text cannot be kept under .dart_tool/assay first, '
      'the file is written where it is, as well as that can be done',
      () async {
        final root = await _project({_options: before});
        // A file stands where the directory would be.
        File(p.join(root, '.dart_tool', 'assay')).writeAsStringSync('');

        final run = await _init(root);

        expect(run.exitCode, 0, reason: run.out);
        expect(_read(root, _options), after);
      },
    );
  });

  test('init leaves a file that is not valid UTF-8 as it is, with the '
      'reason, and exits with 2', () async {
    final root = await _project();
    final options = File(p.join(root, _options))
      ..writeAsBytesSync([...'# caf'.codeUnits, 0xE9, 0x0A]);

    final run = await _init(root);

    expect(run.exitCode, 2);
    expect(
      run.out,
      contains('  x Left as it is: it cannot be read: it is not valid UTF-8'),
    );
    expect(options.readAsBytesSync(), [...'# caf'.codeUnits, 0xE9, 0x0A]);
  });

  test('init writes ASCII characters only where standard output is no '
      'terminal, and marks a file and a line with colour on one', () async {
    final root = await _project({_shared: '{"hooks": []}'});

    final plain = await _init(root, _withAgent);
    final coloured = await _init(root, [..._withAgent, '--color', 'always']);

    expect(nonAsciiIn(plain.out), isEmpty);
    expect(
      coloured.out,
      contains('\x1B[1manalysis_options.yaml\x1B[0m  \x1B[2m[no change]'),
    );
    expect(withoutColour(coloured.out), contains('  x Left as it is: '));
  });
}
