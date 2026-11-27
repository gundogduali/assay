/// Stand-ins for the standard analysis command, so that a test of the
/// harness starts no analysis server unless it means to.
library;

import 'dart:convert';
import 'dart:io';

import 'package:assay_cli/assay_cli.dart';
import 'package:path/path.dart' as p;

/// One diagnostic that [RecordedAnalysis] reports.
typedef RecordedDiagnostic = ({
  String code,
  String severity,
  String file,
  int line,
});

/// A standard analysis command that reports [diagnostics] on the files it is
/// given, each by its path relative to the directory it runs in, and keeps
/// what it was run with. With no diagnostics it reports nothing.
final class RecordedAnalysis {
  /// Creates the command that reports [diagnostics].
  RecordedAnalysis(this.diagnostics);

  /// What the command reports, where it is given the file.
  final List<RecordedDiagnostic> diagnostics;

  /// The directories the command ran in.
  final directories = <String>[];

  /// The files each run was given, relative to its directory.
  final files = <List<String>>[];

  /// The options file of the directory of each run, as it was then.
  final options = <String>[];

  /// Runs the command.
  Future<ProgramRun> call(
    String _,
    List<String> arguments, {
    required String workingDirectory,
  }) async {
    final given = [
      for (final argument in arguments.skip(2))
        p.posix.joinAll(p.split(p.relative(argument, from: workingDirectory))),
    ];
    directories.add(workingDirectory);
    files.add(given);
    options.add(
      File(
        p.join(workingDirectory, 'analysis_options.yaml'),
      ).readAsStringSync(),
    );
    return (
      exitCode: 0,
      stdout: _report([
        for (final diagnostic in diagnostics)
          if (given.contains(diagnostic.file))
            _entry(diagnostic, workingDirectory),
      ]),
      stderr: '',
    );
  }
}

/// The diagnostic [diagnostic] of a run in [directory], as the report of
/// the command writes it.
Map<String, Object> _entry(RecordedDiagnostic diagnostic, String directory) => {
  'code': diagnostic.code,
  'severity': diagnostic.severity,
  'type': diagnostic.severity == 'ERROR' ? 'COMPILE_TIME_ERROR' : 'LINT',
  'location': {
    'file': p.joinAll([directory, ...diagnostic.file.split('/')]),
    'range': {
      'start': {'offset': 0, 'line': diagnostic.line, 'column': 1},
      'end': {'offset': 1, 'line': diagnostic.line, 'column': 2},
    },
  },
  'problemMessage': 'The ${diagnostic.code} of line ${diagnostic.line}.',
};

/// The one line of a report that holds [diagnostics].
String _report(List<Map<String, Object>> diagnostics) =>
    '${jsonEncode({'version': 1, 'diagnostics': diagnostics})}\n';
