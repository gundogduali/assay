/// Both hosts, run on one fixture project: assay's engine through the
/// `check` command, and the analyzer host through the real standard analysis
/// command with assay's plugin loaded by the analysis server.
library;

import 'dart:convert';
import 'dart:io';

import 'package:assay_cli/assay_cli.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

import 'fixtures.dart';
import 'json_values.dart';

/// What one run of `check` with the JSON reporter gave: its exit code, its
/// result as the JSON reporter writes it, and the place of every violation as
/// `<rule> <file>:<line>:<column>`.
typedef CheckRun = ({
  int exitCode,
  Map<String, Object?> result,
  List<String> violations,
});

/// What one run of the standard analysis command gave: its exit code, and
/// every diagnostic it reported as `<SEVERITY> <code> <file>:<line>:<column>`,
/// in the order of the files and of the places in each.
typedef AnalysisRun = ({int exitCode, List<String> diagnostics});

/// What `check` gave in the fixture project named [fixture], run inside the
/// test's own process.
Future<CheckRun> checkFixture(String fixture) =>
    checkProjectAt(fixtureProject(fixture));

/// What `check` gave in the project at [root], run inside the test's own
/// process.
Future<CheckRun> checkProjectAt(String root) async {
  final out = StringBuffer();
  final exitCode = await runAssay([
    'check',
    '--reporter',
    'json',
  ], CommandEnvironment(workingDirectory: root, out: out, err: StringBuffer()));
  return _checkRun(exitCode, '$out');
}

/// What the real command-line program gave in the fixture project named
/// [fixture]: `assay check --reporter json`, started from the project root.
///
/// The program is started from its source in this workspace, with the
/// packages of the workspace. That is how the globally activated command
/// `assay` runs: with packages of its own, and not among the
/// packages of the project it judges.
///
/// The fixture has to be resolved first, see [resolveFixture].
Future<CheckRun> runCheckProgram(String fixture) async {
  final run = await _dart([
    p.join(packageRoot(), 'bin', 'assay.dart'),
    'check',
    '--reporter',
    'json',
  ], fixtureProject(fixture));
  final out = '${run.stdout}';
  if (!out.trimLeft().startsWith('{')) {
    fail(
      'The command-line program gave no result for $fixture '
      '(exit code ${run.exitCode}):\n$out\n${run.stderr}',
    );
  }
  return _checkRun(run.exitCode, out);
}

CheckRun _checkRun(int exitCode, String out) {
  final result = jsonDecode(out) as Map<String, Object?>;
  return (
    exitCode: exitCode,
    result: result,
    violations: [
      for (final violation in jsonList(result['violations']))
        if (violation case {
          'rule': final String rule,
          'file': final String file,
          'range': {
            'startLine': final int line,
            'startColumn': final int column,
          },
        })
          '$rule $file:$line:$column',
    ],
  );
}

/// Resolves the packages of the fixture project named [fixture].
Future<void> resolveFixture(String fixture) =>
    resolveProjectAt(fixtureProject(fixture));

/// Resolves the packages of the project at [root], a fixture project or a
/// copy of one.
Future<void> resolveProjectAt(String root) async {
  // Every package a fixture needs is one the workspace itself resolved.
  final resolution = await _dart(['pub', 'get', '--offline'], root);
  if (resolution.exitCode != 0) {
    fail('The project at $root did not resolve:\n${resolution.stderr}');
  }
}

/// What the standard analysis command gave in the fixture project named
/// [fixture], after resolving the fixture.
///
/// This is slow: the analysis server compiles the plugin on first use.
Future<AnalysisRun> analyzeFixture(String fixture) async {
  await resolveFixture(fixture);
  return runAnalysisCommand(fixture);
}

/// What the real standard analysis command, `dart analyze`, gave in the
/// fixture project named [fixture]. [environment] is added to the
/// environment the command runs in.
///
/// The fixture has to be resolved first, see [resolveFixture].
Future<AnalysisRun> runAnalysisCommand(
  String fixture, {
  Map<String, String> environment = const {},
}) => runAnalysisCommandAt(fixtureProject(fixture), environment: environment);

/// What the real standard analysis command, `dart analyze`, gave in the
/// project at [project], whose packages are resolved. [environment] is
/// added to the environment the command runs in. The diagnostics name
/// their files relative to [project], a diagnostic of an options file or
/// of the pubspec among them.
Future<AnalysisRun> runAnalysisCommandAt(
  String project, {
  Map<String, String> environment = const {},
}) async {
  final analysis = await _dart(
    ['analyze', '--format=json'],
    project,
    environment: environment,
  );
  final report = LineSplitter.split(
    '${analysis.stdout}',
  ).firstWhere((line) => line.startsWith('{'), orElse: () => '');
  if (report.isEmpty) {
    fail(
      'The standard analysis command gave no report for $project:\n'
      '${analysis.stdout}\n${analysis.stderr}',
    );
  }
  final found =
      <({String file, int line, int column, String text})>[
        if (jsonDecode(report) case {
          'diagnostics': final List<Object?> entries,
        })
          for (final entry in entries)
            if (entry case {
              'code': final String code,
              'severity': final String severity,
              'location': {
                'file': final String path,
                'range': {
                  'start': {'line': final int line, 'column': final int column},
                },
              },
            })
              (
                file: p.posix.joinAll(p.split(p.relative(path, from: project))),
                line: line,
                column: column,
                text: '$severity $code',
              )
            else
              throw FormatException(
                'Not a diagnostic of the JSON report',
                entry,
              ),
      ]..sort((a, b) {
        final byFile = a.file.compareTo(b.file);
        if (byFile != 0) return byFile;
        final byLine = a.line.compareTo(b.line);
        return byLine != 0 ? byLine : a.column.compareTo(b.column);
      });
  return (
    exitCode: analysis.exitCode,
    diagnostics: [
      for (final one in found)
        '${one.text} ${one.file}:${one.line}:${one.column}',
    ],
  );
}

Future<ProcessResult> _dart(
  List<String> arguments,
  String directory, {
  Map<String, String> environment = const {},
}) => Process.run(
  Platform.resolvedExecutable,
  arguments,
  workingDirectory: directory,
  environment: environment,
);
