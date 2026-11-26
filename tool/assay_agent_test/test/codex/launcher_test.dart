/// The POSIX launcher of the agent plugin as Codex runs it: by the commands
/// of the hooks file for Codex, with the plugin's root written in place of
/// `${PLUGIN_ROOT}` as Codex writes it, run by sh in the directory the
/// session works in, with the variables Codex gives a hook of a plugin.
/// Codex runs a command with the person's login shell; sh without a login
/// stands in for it here, so that no profile of the person takes part.
///
/// Under Codex the launcher takes the plugin's root and its data directory
/// from Codex's names, `PLUGIN_ROOT` and `PLUGIN_DATA`, and never from
/// Claude Code's, which Codex sets as well; it writes into the data
/// directory alone, so that the files of the plugin, by whose digest Codex
/// trusts its hooks, stay as they are; and it never ends with exit code 2,
/// which blocks the agent, under sh nor under dash.
///
/// The first test builds the program for real. The others build it with a
/// stand-in for `dart` on PATH, which writes a small shell script where
/// `dart compile exe` writes the executable, so that no test waits for a
/// real build.
@Tags(['processes'])
@TestOn('!windows')
library;

import 'dart:convert';
import 'dart:io';

import 'package:test/test.dart';

import '../support/codex_protocol.dart';
import '../support/codex_wiring.dart';
import '../support/files.dart';

/// The agent plugin of this checkout, which the launcher only reads.
final String _plugin = codexPluginRoot();

/// The shells the launcher is run with: sh, and dash where it is
/// installed, as `/bin/sh` is on Debian and Ubuntu.
final List<String> _shells = [
  'sh',
  if (Process.runSync('sh', ['-c', 'command -v dash']).exitCode == 0) 'dash',
];

/// The directory of the Dart SDK this test runs with, and the system's,
/// as PATH.
final String _path =
    '${File(Platform.resolvedExecutable).parent.path}:/usr/bin:/bin';

/// Every file below [root], by its path relative to it, with its bytes.
Map<String, List<int>> _contents(String root) => {
  for (final file in filesBelow(root))
    file: File(pathIn(root, file)).readAsBytesSync(),
};

/// What a run of a hook ended with.
typedef _Run = ({int exitCode, String out, String err});

/// The hooks of a test as Codex runs them: with [shell], in [project],
/// the directory the session works in, and with [environment] alone.
final class _Hooks {
  _Hooks({required this.project, required this.environment, this.shell = 'sh'});

  final String project;

  final Map<String, String> environment;

  final String shell;

  /// Runs [command], a command of the hooks file for Codex with the values
  /// of Codex's variables in place, with [input] on standard input.
  Future<_Run> run(String command, {String input = '{}'}) async {
    final process = await Process.start(
      shell,
      ['-c', command],
      workingDirectory: project,
      environment: environment,
      includeParentEnvironment: false,
    );
    process.stdin.write(input);
    await process.stdin.close();
    final out = process.stdout.transform(utf8.decoder).join();
    final err = process.stderr.transform(utf8.decoder).join();
    return (exitCode: await process.exitCode, out: await out, err: await err);
  }
}

/// The command of [hook] as Codex runs it for the plugin of this checkout
/// with the data directory [data].
String _command(CodexHook hook, String data) => codexCommandLine(
  codexWiredCommand(_plugin, hook),
  codexPluginVariables(_plugin, data),
);

/// A directory with a stand-in for `dart`, which writes to the path after
/// `-o` a program that prints `ran` and its arguments.
String _fakeDart() {
  final directory = temporaryDirectory();
  writeFile(directory, 'dart', r'''
#!/bin/sh
out=
while [ $# -gt 0 ]; do
  if [ "$1" = -o ]; then out=$2; shift; fi
  shift
done
printf '#!/bin/sh\necho "ran $*"\ncat >/dev/null\n' >"$out"
chmod +x "$out"
''');
  Process.runSync('chmod', ['+x', pathIn(directory, 'dart')]);
  return directory;
}

/// A data directory whose `bin/` and `told/` exist and that nothing can
/// be written in.
String _unwritableData() {
  final data = temporaryDirectory();
  final parts = [
    for (final part in ['bin', 'told']) pathIn(data, part),
  ];
  for (final part in parts) {
    Directory(part).createSync();
  }
  Process.runSync('chmod', ['555', ...parts, data]);
  addTearDown(() => Process.runSync('chmod', ['755', data, ...parts]));
  return data;
}

void main() {
  test('the hooks of the hooks file for Codex build the program into '
      'PLUGIN_DATA and not into CLAUDE_PLUGIN_DATA, run it for the agent '
      'codex in the directory the session works in, and leave every file '
      'of the plugin as it was', () async {
    final data = temporaryDirectory();
    final elsewhere = temporaryDirectory();
    final project = temporaryDirectory();
    final before = _contents(_plugin);
    final hooks = _Hooks(
      project: project,
      environment: {
        ...codexPluginVariables(_plugin, data),
        // Claude Code's names, as a session inherits them from a session
        // of Claude Code that started Codex, and a project of Claude Code.
        'CLAUDE_PLUGIN_ROOT': pathIn(elsewhere, 'plugin'),
        'CLAUDE_PLUGIN_DATA': elsewhere,
        'CLAUDE_PROJECT_DIR': elsewhere,
        'HOME': temporaryDirectory(),
        'PUB_CACHE': temporaryDirectory(),
        'PATH': _path,
      },
    );
    Future<_Run> hook(CodexHook hook, String input) =>
        hooks.run(_command(hook, data), input: input);

    final started = await hook(
      CodexHook.sessionStart,
      codexSessionStartInput('startup', {'cwd': project}),
    );
    final edited = await hook(
      CodexHook.afterEdit,
      codexPatchInput(
        '*** Begin Patch\n*** Add File: lib/a.dart\n+int a = 1;\n'
        '*** End Patch',
        more: {'cwd': project},
      ),
    );
    final ended = await hook(CodexHook.turnEnd, codexStopInput());
    final endedAgain = await hook(CodexHook.turnEnd, codexStopInput());

    for (final run in [started, edited, ended, endedAgain]) {
      expect(run.exitCode, 0, reason: run.err);
    }
    expect([started.out, edited.out, endedAgain.out], ['', '', '']);
    final answer = readCodexStopOutput(ended.out);
    expect(answer.blocks, isFalse);
    expect(
      answer.shown,
      allOf(
        startsWith(
          'assay gate: COULD NOT RUN - The program assay is not on '
          'PATH',
        ),
        contains('the environment variable `ASSAY_COMMAND` is not set.'),
      ),
    );
    expect(
      Directory(pathIn(data, 'bin')).listSync().map((it) => nameOf(it.path)),
      [isBuiltProgramOf(_plugin)],
    );
    expect(Directory(elsewhere).listSync(), isEmpty);
    expect(
      Directory(pathIn(project, '.dart_tool/assay_agent')).existsSync(),
      isTrue,
    );
    expect(_contents(_plugin), before);
  });

  group('the launcher under Codex, under', () {
    for (final shell in _shells) {
      test('$shell, never ends with exit code 2 where the data directory '
          'cannot be written, with dart on PATH and without, and tells '
          'the person in an answer Codex reads', () async {
        final data = _unwritableData();
        final dart = _fakeDart();
        for (final hook in CodexHook.values) {
          for (final path in ['/usr/bin:/bin', '$dart:/usr/bin:/bin']) {
            final run = await _Hooks(
              project: temporaryDirectory(),
              environment: {
                ...codexPluginVariables(_plugin, data),
                'PATH': path,
              },
              shell: shell,
            ).run(_command(hook, data), input: codexStopInput());

            expect(run.exitCode, 0, reason: '${hook.event}, $path');
            if (hook == CodexHook.afterEdit) {
              expect(run.out, isEmpty, reason: path);
            } else {
              expect(run.out, startsWith('{"systemMessage": "assay-agent: '));
              expect(readCodexStopOutput(run.out).blocks, isFalse);
            }
          }
        }
      });
    }
  });

  test('the launcher under Codex without PLUGIN_DATA tells it by that '
      'name once in a session and never after an edit, and does not take '
      "Claude Code's data directory in its place", () async {
    final temporary = temporaryDirectory();
    final claudeData = temporaryDirectory();
    final hooks = _Hooks(
      project: temporaryDirectory(),
      environment: {
        'PLUGIN_ROOT': _plugin,
        'CLAUDE_PLUGIN_ROOT': _plugin,
        'CLAUDE_PLUGIN_DATA': claudeData,
        'TMPDIR': temporary,
        'PATH': '${_fakeDart()}:/usr/bin:/bin',
      },
    );
    Future<_Run> hook(CodexHook hook, String session) => hooks.run(
      codexCommandLine(codexWiredCommand(_plugin, hook), {
        'PLUGIN_ROOT': _plugin,
      }),
      input: '{"session_id":"$session"}',
    );

    final first = await hook(CodexHook.turnEnd, 'session-1');
    final second = await hook(CodexHook.sessionStart, 'session-1');
    final afterEdit = await hook(CodexHook.afterEdit, 'session-2');

    expect(
      first.out,
      startsWith(
        '{"systemMessage": "assay-agent: PLUGIN_DATA is not set, so the '
        'plugin has nowhere to build its program: the agent did not set '
        'it.',
      ),
    );
    expect([first.exitCode, second.exitCode, afterEdit.exitCode], [0, 0, 0]);
    expect(second.out, isEmpty);
    expect(afterEdit.out, isEmpty);
    expect(Directory(claudeData).listSync(), isEmpty);
  });
}
