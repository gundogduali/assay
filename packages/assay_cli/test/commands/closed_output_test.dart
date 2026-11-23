/// The real program, compiled from its source once for the tests of this
/// file, when what reads its standard output is gone, or standard output
/// is closed: a shell runs it with a pipe to a program that reads nothing,
/// or reads one line.
///
/// Each test starts the Dart program once or twice.
@TestOn('!windows')
@Tags(['processes'])
library;

import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:test/test.dart';

import '../support/compiled_programs.dart';
import '../support/gate_runs.dart';
import '../support/temporary_project.dart';

/// The pubspec of a project that depends on nothing.
const _pubspec = 'name: temporary_project\nenvironment:\n  sdk: ^3.11.0\n';

/// How many violations the long listing has: a console report of well
/// over the 64 kilobytes a pipe holds, so that the program still writes
/// when the reader of one line has gone.
const _many = 6000;

/// A project with [_many] blocking violations in one file.
Future<String> _violatingProject() => temporaryProject({
  'pubspec.yaml': _pubspec,
  'analysis_options.yaml': adoptsCore,
  'lib/a.dart': [
    for (var index = 0; index < _many; index++) 'dynamic a$index = $index;',
    '',
  ].join('\n'),
});

/// The command-line program, compiled for the tests of this file.
const _program = 'bin/assay.dart';

/// Runs the kernel file [program] of the command-line program with
/// [arguments] in [root], through a shell that puts [behind] behind the
/// command: a pipe into another program, or what closes standard output. Gives the exit code of the program itself, what
/// it wrote on standard error, and what the shell wrote on standard
/// output: what the other program let through.
Future<({int exitCode, String err, String out})> _run(
  String program,
  String root,
  List<String> arguments, {
  required String behind,
}) async {
  final err = File(
    p.join(Directory(root).parent.path, '${p.basename(root)}.err'),
  );
  addTearDown(() {
    if (err.existsSync()) err.deleteSync();
  });
  final run = await Process.run(
    'bash',
    [
      '-c',
      '"\$DART" "\$ASSAY" "\$@" 2>"\$ERR" $behind; exit "\${PIPESTATUS[0]}"',
      'bash',
      ...arguments,
    ],
    workingDirectory: root,
    environment: {
      'DART': Platform.resolvedExecutable,
      'ASSAY': program,
      'ERR': err.path,
    },
  );
  return (
    exitCode: run.exitCode,
    err: err.readAsStringSync(),
    out: '${run.stdout}',
  );
}

void main() {
  final programs = CompiledPrograms();
  Future<({int exitCode, String err, String out})> runBehind(
    String root,
    List<String> arguments, {
    required String behind,
  }) async =>
      _run(await programs.kernelOf(_program), root, arguments, behind: behind);

  group('the program, when what reads its standard output has gone before '
      'it writes,', () {
    test('ends with the exit code of its command and writes nothing on '
        'standard error: the usage, a judgement that fails in either '
        'form, and one that passes', () async {
      final failing = await _violatingProject();
      final clean = await temporaryProject({
        'pubspec.yaml': _pubspec,
        'analysis_options.yaml': adoptsCore,
        'lib/a.dart': 'int a = 1;\n',
      });

      final runs = [
        (await runBehind(clean, ['--help'], behind: '| true'), 0),
        (await runBehind(clean, ['check'], behind: '| true'), 0),
        (await runBehind(failing, ['check'], behind: '| true'), 1),
        (
          await runBehind(failing, [
            'check',
            '--reporter',
            'json',
          ], behind: '| true'),
          1,
        ),
      ];

      for (final (index, (run, exitCode)) in runs.indexed) {
        expect(run.exitCode, exitCode, reason: 'run $index: ${run.err}');
        expect(run.err, isEmpty, reason: 'run $index');
      }
    });

    test('ends in the same way when it goes in the middle of a long '
        'listing, and when standard output is closed', () async {
      final failing = await _violatingProject();

      final oneLine = await runBehind(failing, [
        'check',
      ], behind: '| head -n 1');
      final closed = await runBehind(failing, ['check'], behind: '>&-');

      expect(oneLine.out, startsWith('assay check * core'));
      expect(oneLine.exitCode, 1, reason: oneLine.err);
      expect(oneLine.err, isEmpty);
      expect(closed.exitCode, 1, reason: closed.err);
      expect(closed.err, isEmpty);
    });
  });

  group('init, when what reads its standard output has gone,', () {
    test('does not end as if all were said: it names on standard error '
        'each file it wrote, and ends with the exit code of a program '
        'that could not run', () async {
      final root = await temporaryProject({'pubspec.yaml': _pubspec});

      final run = await runBehind(root, [
        'init',
        '--agent',
        'claude-code',
      ], behind: '| true');

      expect(run.exitCode, 3, reason: run.err);
      expect(
        run.err,
        'assay init: `analysis_options.yaml` was created and '
        '`.claude/settings.json` was created, and that could not be '
        'reported: standard output is closed.\n',
      );
      expect(File(p.join(root, 'analysis_options.yaml')).existsSync(), isTrue);
      expect(File(p.join(root, '.claude/settings.json')).existsSync(), isTrue);
    });

    test(
      'ends with the exit code it has earned when it wrote no file',
      () async {
        final root = await temporaryProject({'pubspec.yaml': _pubspec});
        await runProgram(root, ['init']);

        final again = await runBehind(root, ['init'], behind: '| true');

        expect(again.exitCode, 0, reason: again.err);
        expect(again.err, isEmpty);
      },
    );
  });
}
