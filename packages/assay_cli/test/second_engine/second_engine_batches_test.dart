/// The second engine on a change of many files, without a program started:
/// the standard analysis command is given the files in several runs, each
/// with an argument list that every operating system takes, and what the
/// runs report is merged. The size of a change never fails the call.
library;

import 'dart:convert';
import 'dart:io';

import 'package:assay/assay.dart';
import 'package:assay_cli/assay_cli.dart';
import 'package:test/test.dart';

import '../support/memory_project.dart';
import '../support/standard_analysis.dart';

/// The most characters Windows takes as the command line of a program;
/// macOS and Linux take more.
const _limitOfWindows = 32767;

/// [count] files of a project, each by its path relative to the project
/// root: as long as the paths of a Flutter app are.
List<String> _files(int count) => [
  for (var index = 0; index < count; index++)
    'lib/${'feature_directory_name/' * 3}some_widget_file_number_$index.dart',
];

/// How long the command line of a program started with [executable] and
/// [arguments] is at the most, in bytes, each argument in quotes.
int _commandLineOf(String executable, List<String> arguments) => [
  executable,
  ...arguments,
].fold(0, (sum, argument) => sum + utf8.encode(argument).length + 3);

/// A program runner that starts nothing and behaves like an operating
/// system: it refuses an argument list that is too long, as a
/// [ProcessException], and else answers with what [reports] makes of the
/// files the call names. It keeps the files of every call in [calls].
final class _Runs {
  _Runs({this.reports = _nothing, this.takes = Duration.zero});

  final List<Map<String, Object?>> Function(List<String> files) reports;

  /// How long each run takes.
  final Duration takes;

  final List<List<String>> calls = [];

  static List<Map<String, Object?>> _nothing(List<String> files) => const [];

  Future<ProgramRun> run(
    String executable,
    List<String> arguments, {
    required String workingDirectory,
  }) async {
    if (_commandLineOf(executable, arguments) > _limitOfWindows) {
      throw ProcessException(
        executable,
        arguments,
        'Argument list too long',
        7,
      );
    }
    expect(arguments.take(2), ['analyze', '--format=json']);
    final files = arguments.skip(2).toList();
    calls.add(files);
    if (takes > Duration.zero) await Future<void>.delayed(takes);
    return (exitCode: 0, stdout: reportOf(reports(files)), stderr: '');
  }
}

void main() {
  group('the second engine, on a change of 5,000 files, whose paths are '
      'more than an argument list holds,', () {
    final project = memoryProject({'lib/a.dart': 'int one = 1;\n'});
    final files = _files(5000);
    final paths = [for (final file in files) project.absolutePath(file)];

    test('does not fail with "Argument list too long": it runs the '
        'standard analysis command several times, each time with an '
        'argument list well under the limit of Windows, and names every '
        'file to exactly one run', () async {
      final runs = _Runs();

      final outcome = await SecondEngine(
        rules: ruleRegistry,
        dartExecutable: '/sdk/bin/dart',
        run: runs.run,
      ).judge(project, files: files);

      expect(outcome, isA<SecondEngineResult>());
      expect(runs.calls.length, greaterThan(1));
      expect(runs.calls.expand((call) => call).toList(), paths);
      for (final call in runs.calls) {
        expect(
          _commandLineOf('/sdk/bin/dart', [
            'analyze',
            '--format=json',
            ...call,
          ]),
          lessThanOrEqualTo(SecondEngine.argumentBytesOfOneRun),
        );
      }
      expect(
        SecondEngine.argumentBytesOfOneRun,
        lessThan(_limitOfWindows * 2 ~/ 3),
      );
    });

    test('merges what the runs report: the diagnostics of every run are in '
        'the result, in the order of their files', () async {
      // Each run reports on the first and on the last file it was given.
      final runs = _Runs(
        reports: (files) => [
          diagnostic(code: 'a_lint', file: files.last),
          diagnostic(code: 'an_error', file: files.first, severity: 'ERROR'),
        ],
      );

      final outcome = await SecondEngine(
        rules: ruleRegistry,
        run: runs.run,
      ).judge(project, files: files);

      final result = outcome as SecondEngineResult;
      final firsts = [for (final call in runs.calls) call.first];
      final lasts = [for (final call in runs.calls) call.last];
      expect(runs.calls.length, greaterThan(2));
      expect(
        {for (final error in result.compileErrors) error.file},
        {for (final path in firsts) project.relativePath(path)},
      );
      expect([
        for (final violation in result.violations) violation.file,
      ], [for (final path in lasts) project.relativePath(path)]..sort());
    });

    test('fails as a whole when one of the runs fails: what the other runs '
        'reported is never taken for the result', () async {
      var calls = 0;
      final outcome = await SecondEngine(
        rules: ruleRegistry,
        run: (executable, arguments, {required workingDirectory}) async =>
            ++calls == 2
            ? (exitCode: 64, stdout: '', stderr: 'It broke.')
            : (exitCode: 0, stdout: reportOf(const []), stderr: ''),
      ).judge(project, files: files);

      expect(
        outcome,
        isA<SecondEngineFailure>().having(
          (failure) => failure.reason,
          'reason',
          allOf(
            startsWith('The standard analysis command gave no report'),
            contains('It broke.'),
            contains('run 2 of '),
          ),
        ),
      );
    });

    test('keeps the time limit for the runs together, and starts no run '
        'once it is reached', () async {
      final runs = _Runs(takes: const Duration(milliseconds: 30));

      final outcome = await SecondEngine(
        rules: ruleRegistry,
        run: runs.run,
        timeLimit: const Duration(milliseconds: 100),
      ).judge(project, files: files);

      expect(
        outcome,
        isA<SecondEngineFailure>().having(
          (failure) => failure.reason,
          'reason',
          startsWith(
            'The standard analysis command did not end within 0.1 seconds '
            'and was stopped',
          ),
        ),
      );
      expect(runs.calls.length, inInclusiveRange(1, 5));
    });
  });

  group('the second engine, on a change whose paths one argument list '
      'holds,', () {
    test('runs the standard analysis command once', () async {
      final project = memoryProject({'lib/a.dart': 'int one = 1;\n'});
      final runs = _Runs();

      await SecondEngine(
        rules: ruleRegistry,
        run: runs.run,
      ).judge(project, files: _files(20));

      expect(runs.calls, hasLength(1));
      expect(runs.calls.single, hasLength(20));
    });
  });
}
