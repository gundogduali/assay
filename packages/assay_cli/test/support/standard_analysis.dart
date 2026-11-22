/// What the standard analysis command writes, for the tests of the second
/// engine that start no program.
library;

import 'dart:convert';
import 'dart:io';

import 'package:assay/assay.dart';
import 'package:assay_cli/assay_cli.dart';
import 'package:path/path.dart' as p;

import 'fixtures.dart';
import 'memory_project.dart';

/// The name of the fixture project the recorded report was taken in.
///
/// The name starts with a dot because one file of the fixture has a syntax
/// error: the formatter, which the leg runs over the packages, refuses a
/// file that does not parse and skips a directory whose name starts with a
/// dot.
const recordedFixture = '.second_engine_project';

/// What `dart analyze --format=json` of Dart 3.11.3 wrote on standard output
/// in the fixture project [recordedFixture], with assay's plugin loaded:
/// recorded as it was, one diagnostic to a line here, and with the root of
/// the project replaced by `{root}`.
///
/// The fixture has a syntax error, an SDK lint that its options file raises
/// to a warning, a violation of a rule of assay, a warning of the analyzer's
/// own and an SDK lint at info. The command wrote everything twice except
/// the violation of assay's rule.
const recordedReport = '''
{"version":1,"diagnostics":[
{"code":"expected_token","severity":"ERROR","type":"SYNTACTIC_ERROR","location":{"file":"{root}/lib/broken.dart","range":{"start":{"offset":24,"line":2,"column":10},"end":{"offset":25,"line":2,"column":11}}},"problemMessage":"Expected to find ';'."},
{"code":"expected_token","severity":"ERROR","type":"SYNTACTIC_ERROR","location":{"file":"{root}/lib/broken.dart","range":{"start":{"offset":24,"line":2,"column":10},"end":{"offset":25,"line":2,"column":11}}},"problemMessage":"Expected to find ';'."},
{"code":"unawaited_futures","severity":"WARNING","type":"LINT","location":{"file":"{root}/lib/blocking.dart","range":{"start":{"offset":59,"line":4,"column":3},"end":{"offset":63,"line":4,"column":7}}},"problemMessage":"Missing an 'await' for the 'Future' computed by this expression.","correctionMessage":"Try adding an 'await' or wrapping the expression with 'unawaited'.","documentation":"https://dart.dev/diagnostics/unawaited_futures"},
{"code":"unawaited_futures","severity":"WARNING","type":"LINT","location":{"file":"{root}/lib/blocking.dart","range":{"start":{"offset":59,"line":4,"column":3},"end":{"offset":63,"line":4,"column":7}}},"problemMessage":"Missing an 'await' for the 'Future' computed by this expression.","correctionMessage":"Try adding an 'await' or wrapping the expression with 'unawaited'.","documentation":"https://dart.dev/diagnostics/unawaited_futures"},
{"code":"avoid_non_null_assertion","severity":"WARNING","type":"STATIC_WARNING","location":{"file":"{root}/lib/of_assay.dart","range":{"start":{"offset":34,"line":1,"column":35},"end":{"offset":35,"line":1,"column":36}}},"problemMessage":"The '!' operator throws at run time when the value is null.","correctionMessage":"Handle the null case: test for null, or use '??', '?.' or a null-check pattern."},
{"code":"unused_local_variable","severity":"WARNING","type":"STATIC_WARNING","location":{"file":"{root}/lib/own_warning.dart","range":{"start":{"offset":23,"line":2,"column":9},"end":{"offset":29,"line":2,"column":15}}},"problemMessage":"The value of the local variable 'unused' isn't used.","correctionMessage":"Try removing the variable or using it.","documentation":"https://dart.dev/diagnostics/unused_local_variable"},
{"code":"unused_local_variable","severity":"WARNING","type":"STATIC_WARNING","location":{"file":"{root}/lib/own_warning.dart","range":{"start":{"offset":23,"line":2,"column":9},"end":{"offset":29,"line":2,"column":15}}},"problemMessage":"The value of the local variable 'unused' isn't used.","correctionMessage":"Try removing the variable or using it.","documentation":"https://dart.dev/diagnostics/unused_local_variable"},
{"code":"prefer_single_quotes","severity":"INFO","type":"LINT","location":{"file":"{root}/lib/advisory.dart","range":{"start":{"offset":17,"line":1,"column":18},"end":{"offset":24,"line":1,"column":25}}},"problemMessage":"Unnecessary use of double quotes.","correctionMessage":"Try using single quotes unless the string contains single quotes.","documentation":"https://dart.dev/diagnostics/prefer_single_quotes"},
{"code":"prefer_single_quotes","severity":"INFO","type":"LINT","location":{"file":"{root}/lib/advisory.dart","range":{"start":{"offset":17,"line":1,"column":18},"end":{"offset":24,"line":1,"column":25}}},"problemMessage":"Unnecessary use of double quotes.","correctionMessage":"Try using single quotes unless the string contains single quotes.","documentation":"https://dart.dev/diagnostics/prefer_single_quotes"}
]}
''';

/// A project in memory that holds the Dart files of the fixture project
/// [recordedFixture], as they are on disk.
Project memoryProjectOfRecordedFixture() {
  final lib = Directory(p.join(fixtureProject(recordedFixture), 'lib'));
  return memoryProject({
    for (final file in lib.listSync().whereType<File>())
      'lib/${p.basename(file.path)}': file.readAsStringSync(),
  });
}

/// The standard output of the command for [recorded], a report in which
/// `{root}` stands for the project root: one line, as the command writes
/// it, with every file below [root].
String reportIn(String root, [String recorded = recordedReport]) {
  final report = recorded.replaceAllMapped(
    RegExp(r'"\{root\}/([^"]*)"'),
    (match) => jsonEncode(p.joinAll([root, ...p.posix.split(match[1] ?? '')])),
  );
  return '${LineSplitter.split(report).join()}\n';
}

/// The standard output of the command for [diagnostics], each made by
/// [diagnostic].
String reportOf(List<Map<String, Object?>> diagnostics) =>
    '${jsonEncode({'version': 1, 'diagnostics': diagnostics})}\n';

/// One diagnostic as the command writes it, in the shape of the recorded
/// report, with no message of how to correct it. [file] is the absolute
/// path of its file, and [at] the range it covers there: the first
/// character of the file unless given.
Map<String, Object?> diagnostic({
  required String code,
  required String file,
  String severity = 'INFO',
  ViolationRange at = const ViolationRange(
    startLine: 1,
    startColumn: 1,
    endLine: 1,
    endColumn: 2,
  ),
}) => {
  'code': code,
  'severity': severity,
  'type': 'LINT',
  'location': {
    'file': file,
    'range': {
      'start': {'offset': 0, 'line': at.startLine, 'column': at.startColumn},
      'end': {'offset': 1, 'line': at.endLine, 'column': at.endColumn},
    },
  },
  'problemMessage': 'Something is wrong.',
};

/// A program runner that starts nothing: it answers every call with
/// [stdout], [stderr] and [exitCode], and keeps what it was called with in
/// [calls].
final class RecordedRuns {
  /// Creates a runner that answers with the parts given.
  RecordedRuns({this.stdout = '', this.stderr = '', this.exitCode = 0});

  /// What the program wrote on standard output.
  final String stdout;

  /// What the program wrote on standard error.
  final String stderr;

  /// The exit code of the program.
  final int exitCode;

  /// Every call so far: the program, its arguments and where it ran.
  final List<({String executable, List<String> arguments, String directory})>
  calls = [];

  /// The runner itself, to hand to a second engine.
  Future<ProgramRun> run(
    String executable,
    List<String> arguments, {
    required String workingDirectory,
  }) async {
    calls.add((
      executable: executable,
      arguments: arguments,
      directory: workingDirectory,
    ));
    return (exitCode: exitCode, stdout: stdout, stderr: stderr);
  }
}
