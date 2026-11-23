/// A Dart file that is not valid UTF-8, in `check` and in `gate`, with
/// assay's own engine for real and a standard analysis command that is
/// recorded. The analyzer reads such a file as if it were not there and
/// the Dart compiler does not compile it, so it is never judged with
/// nothing found: it is not judged, with the reason, and fails.
library;

import 'dart:io';

import 'package:assay/assay.dart';
import 'package:assay_cli/assay_cli.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

import '../support/configuration_marks.dart';
import '../support/gate_runs.dart';
import '../support/temporary_project.dart';
import '../support/throwaway_repository.dart';

const _session = 'abc123';

/// What `lib/latin.dart` holds: one byte of Latin-1 in a comment, which is
/// no UTF-8, and below it a `dynamic`, a `!` and an unused variable.
final List<int> _latin = [
  ...'// caf'.codeUnits,
  0xE9,
  ...'\n'
          'dynamic lengthOf(String? text) {\n'
          '  var unused = 1;\n'
          '  return text!.length;\n'
          '}\n'
      .codeUnits,
];

/// A project that adopts the core preset, with `lib/latin.dart` and a
/// clean file.
Future<String> _project() async {
  final root = await temporaryProject({
    ...publishablePackage,
    'analysis_options.yaml': adoptsCore,
    'lib/clean.dart': 'int one() => 1;\n',
  });
  File(p.join(root, 'lib', 'latin.dart')).writeAsBytesSync(_latin);
  return root;
}

/// The compile errors of [result], a result as the JSON reporter writes
/// it, each as `<file>:<line>:<column> <code>`.
List<String> _compileErrorsOf(Map<String, Object?>? result) => [
  for (final error in result?['compileErrors'] as List<Object?>? ?? const [])
    if (error case {
      'file': final String file,
      'code': final String code,
      'range': {'startLine': final int line, 'startColumn': final int column},
    })
      '$file:$line:$column $code',
];

void main() {
  group('a Dart file that is not valid UTF-8, `lib/latin.dart` with one '
      'byte of Latin-1 in a comment, a `dynamic`, a `!` and an unused '
      'variable,', () {
    test("is not judged by assay's engine, which says why in the place of "
        'a compile error, and fails the judgement', () async {
      final project = Project(await _project());
      addTearDown(project.dispose);

      final result = await Engine(
        rules: ruleRegistry,
      ).judge(project, project.readConfiguration(ruleRegistry));

      expect(
        [for (final file in result.files) '${file.path} ${file.status.key}'],
        ['lib/clean.dart judged', 'lib/latin.dart not_judged'],
      );
      expect(result.violations, isEmpty);
      expect(result.verdict, Verdict.fail);
      expect(result.failedBecause, [FailureReason.compileError]);
      final error = result.compileErrors.single;
      expect(error.file, 'lib/latin.dart');
      expect(error.code, 'file_is_not_utf8');
      expect(
        error.message,
        'assay could not judge this file: it is not valid UTF-8, at line 1. '
        'The Dart compiler does not compile such a file, and the analyzer '
        'reads it as if it were not there. Save the file as UTF-8.',
      );
    });

    test('fails `check`, which exits with 1 and names the file as not '
        'judged', () async {
      final root = await _project();

      final run = await runProgram(root, ['check', '--reporter', 'json']);
      final console = await runProgram(root, ['check']);

      expect(run.exitCode, 1);
      expect(run.out, contains('"verdict": "fail"'));
      expect(run.out, contains('"filesNotJudged": 1'));
      expect(run.out, contains('"code": "file_is_not_utf8"'));
      expect(console.exitCode, 1);
      expect(console.out, contains('[not judged * 1 compile error]'));
      expect(console.out, contains('file_is_not_utf8'));
    });

    test('fails the project judgement of `gate`', () async {
      final root = await _project();

      final run = await runGate(root, ['--reporter', 'json']);

      expect(run.exitCode, 1);
      expect(run.result, containsPair('failedBecause', ['compile_error']));
      expect(filesOf(run.result), [
        'lib/clean.dart judged',
        'lib/latin.dart not_judged',
      ]);
      expect(_compileErrorsOf(run.result), [
        'lib/latin.dart:1:1 file_is_not_utf8',
      ]);
    });

    test('fails `gate --scope changed` when it is a changed file: it is '
        'never judged with nothing found', () async {
      final root = await _project();
      final repository = ThrowawayRepository.at(root)
        ..write('.gitignore', '.dart_tool/\n')
        ..commit();
      observeSession(
        projectRoot: root,
        session: _session,
        by: SessionObserver.sessionStart,
        means: ObservationMeans(
          configurationMark: markOf(root),
          now: () => theDayOfTheGate,
          git: hermeticGit,
        ),
      );
      File(
        p.join(repository.root, 'lib', 'latin.dart'),
      ).writeAsBytesSync([..._latin, ...'int two() => 2;\n'.codeUnits]);

      final run = await runGate(root, [
        '--scope',
        'changed',
        '--reporter',
        'json',
        '--session',
        _session,
      ]);

      expect(run.exitCode, 1);
      expect(run.result, containsPair('verdict', 'fail'));
      expect(run.result, containsPair('failedBecause', ['compile_error']));
      expect(filesOf(run.result), ['lib/latin.dart not_judged changed']);
      expect(_compileErrorsOf(run.result), [
        'lib/latin.dart:1:1 file_is_not_utf8',
      ]);
      expect(
        messageOf(run.result).text,
        allOf(
          startsWith(
            'assay gate: FAIL - scope: changed files - 0 blocking, '
            '0 advisory, 1 file not judged, 1 changed file\n',
          ),
          contains('it is not valid UTF-8, at line 1.'),
        ),
      );
    });
  });

  group('a Dart file that cannot be read at all', () {
    test("is not judged by assay's engine, which says why, and fails the "
        'judgement', () async {
      final root = await temporaryProject({
        ...publishablePackage,
        'analysis_options.yaml': adoptsCore,
        'lib/locked.dart': assertion,
      });
      final locked = p.join(root, 'lib', 'locked.dart');
      Process.runSync('chmod', ['000', locked]);
      addTearDown(() => Process.runSync('chmod', ['600', locked]));
      if (_canBeRead(locked)) {
        markTestSkipped('The file can be read all the same.');
        return;
      }
      final project = Project(root);
      addTearDown(project.dispose);

      final result = await Engine(
        rules: ruleRegistry,
      ).judge(project, project.readConfiguration(ruleRegistry));

      expect(
        [for (final file in result.files) '${file.path} ${file.status.key}'],
        ['lib/locked.dart not_judged'],
      );
      expect(result.verdict, Verdict.fail);
      expect(result.compileErrors.single.code, 'file_cannot_be_read');
      expect(
        result.compileErrors.single.message,
        startsWith('assay could not judge this file: it cannot be read'),
      );
    }, testOn: '!windows');
  });
}

bool _canBeRead(String file) {
  try {
    File(file).readAsBytesSync();
    return true;
  } on FileSystemException {
    return false;
  }
}
