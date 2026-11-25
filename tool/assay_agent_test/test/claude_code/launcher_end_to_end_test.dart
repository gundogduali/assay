/// The hooks of the agent plugin for Claude Code as Claude Code runs them:
/// through the POSIX launcher, which builds the plugin's program into a
/// data directory of its own at first use, with the hook inputs on standard
/// input and the real program assay of this workspace named by the setting
/// of the plugin, in a throwaway git project that adopts the development
/// variant of the `core` preset.
@Tags(['end_to_end'])
@TestOn('!windows')
library;

import 'dart:convert';
import 'dart:io';

import 'package:test/test.dart';

import '../support/compiled_programs.dart';
import '../support/files.dart';

const _session = 'session-1';

/// The function of the project, with a violation of a blocking rule of the
/// `core` preset.
const _assertion = 'int one([int? value]) => value!;\n';

/// The same function without it.
const _fixed = 'int one([int? value]) => value ?? 1;\n';

/// The root of the workspace, two levels above this package.
String _workspace() =>
    Directory(pathIn(packageRoot(), '../..')).resolveSymbolicLinksSync();

/// A new project in a git repository that adopts the development variant
/// of the `core` preset, with its packages fetched and a program that uses
/// the one function of its library.
String _project(String workspace) {
  final root = temporaryDirectory();
  writeFile(
    root,
    'pubspec.yaml',
    'name: launched_project\n'
        'publish_to: none\n'
        'environment:\n'
        '  sdk: ^3.11.0\n'
        'dev_dependencies:\n'
        '  assay_lints:\n'
        '    path: ${pathIn(workspace, 'packages/assay_lints')}\n',
  );
  writeFile(
    root,
    'analysis_options.yaml',
    'include: ${pathIn(workspace, 'development_variants/core.yaml')}\n',
  );
  writeFile(root, 'lib/one.dart', 'int one([int? value]) => value ?? 0;\n');
  writeFile(
    root,
    'bin/main.dart',
    "import 'package:launched_project/one.dart';\n\n"
        'void main() => print(one() + one(2));\n',
  );
  writeFile(root, '.gitignore', '.dart_tool/\n');
  for (final command in [
    [Platform.resolvedExecutable, 'pub', 'get', '--offline'],
    ['git', 'init', '-q', '.'],
    ['git', 'add', '-A'],
    [
      'git',
      '-c',
      'user.email=test@example.com',
      '-c',
      'user.name=test',
      'commit',
      '-qm',
      'start',
    ],
  ]) {
    final run = Process.runSync(
      command.first,
      command.skip(1).toList(),
      workingDirectory: root,
    );
    expect(run.exitCode, 0, reason: '$command: ${run.stderr}');
  }
  return root;
}

void main() {
  test('session start, an edit that adds a violation, a turn end that '
      'blocks with it, the fix and a turn end in silence', () async {
    final workspace = _workspace();
    final project = _project(workspace);
    final data = temporaryDirectory();
    final environment = {
      'CLAUDE_PLUGIN_ROOT': pathIn(workspace, 'plugins/assay-agent'),
      'CLAUDE_PLUGIN_DATA': data,
      'CLAUDE_PROJECT_DIR': project,
      'CLAUDE_PLUGIN_OPTION_ASSAY_COMMAND':
          'dart ${pathIn(workspace, 'packages/assay_cli/bin/assay.dart')}',
      'PATH':
          '${File(Platform.resolvedExecutable).parent.path}:'
          '${Platform.environment['PATH']}',
    };

    Future<ProcessResult> hook(String event, Map<String, Object?> input) =>
        _launched(environment, event, {
          'session_id': _session,
          'cwd': project,
          ...input,
        });

    final started = await hook('session-start', {
      'hook_event_name': 'SessionStart',
      'source': 'startup',
    });
    writeFile(project, 'lib/one.dart', _assertion);
    final edited = await hook('after-edit', {
      'hook_event_name': 'PostToolUse',
      'tool_name': 'Write',
      'tool_input': {
        'file_path': pathIn(project, 'lib/one.dart'),
        'content': _assertion,
      },
      'tool_response': {'type': 'update'},
    });
    final blocked = await hook('turn-end', {'hook_event_name': 'Stop'});
    writeFile(project, 'lib/one.dart', _fixed);
    final passed = await hook('turn-end', {'hook_event_name': 'Stop'});

    for (final run in [started, edited]) {
      expect(run.stdout, isEmpty, reason: '${run.stderr}');
      expect(run.exitCode, 0, reason: '${run.stderr}');
    }
    expect(blocked.exitCode, 0, reason: '${blocked.stderr}');
    expect(jsonDecode('${blocked.stdout}'), {
      'decision': 'block',
      'reason': allOf(
        startsWith(
          'assay gate: FAIL - scope: changed files - 1 blocking, 0 '
          'advisory, 1 changed file\n',
        ),
        contains(
          'Blocking violations (1)\nlib/one.dart\n'
          '  1:31 avoid_non_null_assertion: ',
        ),
        endsWith(
          'Full report: .dart_tool/assay_agent/reports/'
          'gate-changed-s-$_session.txt',
        ),
      ),
    });
    expect(passed.exitCode, 0, reason: '${passed.stderr}');
    expect(passed.stdout, isEmpty, reason: '${passed.stderr}');
    expect(
      File(pathIn(project, '.dart_tool/assay_agent/hooks.log')).existsSync(),
      isFalse,
    );
    expect(
      Directory(pathIn(data, 'bin')).listSync().map((it) => nameOf(it.path)),
      [isBuiltProgramOf(pathIn(workspace, 'plugins/assay-agent'))],
    );
  });
}

/// Runs the hook of [event] through the POSIX launcher of the plugin that
/// [environment] names, with [environment], in its project, and with
/// [input] on standard input, as Claude Code runs a hook command.
Future<ProcessResult> _launched(
  Map<String, String> environment,
  String event,
  Map<String, Object?> input,
) async {
  final process = await Process.start(
    'sh',
    [
      pathIn(environment['CLAUDE_PLUGIN_ROOT'] ?? '', 'scripts/run.sh'),
      'claude-code',
      event,
    ],
    workingDirectory: environment['CLAUDE_PROJECT_DIR'],
    environment: environment,
  );
  process.stdin.write(jsonEncode(input));
  await process.stdin.close();
  final out = process.stdout.transform(utf8.decoder).join();
  final err = process.stderr.transform(utf8.decoder).join();
  return ProcessResult(
    process.pid,
    await process.exitCode,
    await out,
    await err,
  );
}
