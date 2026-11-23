/// The reporters for the platforms of continuous integration, as `check`
/// and `gate` are asked for them with the `--reporter` option. What each
/// writes for a result is in the tests of the reporter itself.
library;

import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:test/test.dart';

import '../support/gate_runs.dart';
import '../support/sarif_structure.dart';
import '../support/temporary_project.dart';

/// A project with one violation of the blocking rule
/// `avoid_non_null_assertion`, at `lib/violating.dart:1:35`.
Future<String> _project() => temporaryProject({
  ...publishablePackage,
  'analysis_options.yaml': adoptsCore,
  'lib/violating.dart': assertion,
  'lib/clean.dart': 'int one() => 1;\n',
});

/// The reporters, each by the name the `--reporter` option takes, with the
/// check that a text is its report of the project of [_project].
final _reporters = <String, void Function(String report)>{
  'sarif': (report) {
    final written = jsonDecode(report) as Map<String, Object?>;
    expect(sarifMismatches(written), isEmpty);
    expect(written['runs'], [
      containsPair('results', [
        allOf(
          containsPair('ruleId', 'avoid_non_null_assertion'),
          containsPair('level', 'error'),
          containsPair('partialFingerprints', {
            'assayFingerprint/v1': hasLength(64),
          }),
          containsPair('locations', [
            {
              'physicalLocation': {
                'artifactLocation': {
                  'uri': 'lib/violating.dart',
                  'uriBaseId': '%SRCROOT%',
                },
                'region': {
                  'startLine': 1,
                  'startColumn': 35,
                  'endLine': 1,
                  'endColumn': 36,
                },
              },
            },
          ]),
        ),
      ]),
    ]);
  },
  'gitlab': (report) => expect(jsonDecode(report), [
    {
      'description':
          "The '!' operator throws at run time when the value is null.",
      'check_name': 'avoid_non_null_assertion',
      'fingerprint': hasLength(64),
      'severity': 'major',
      'location': {
        'path': 'lib/violating.dart',
        'lines': {'begin': 1},
      },
    },
  ]),
  'github': (report) => expect(
    report,
    '::error file=lib/violating.dart,line=1,col=35,'
    "title=avoid_non_null_assertion::The '!' operator throws at run time "
    'when the value is null.%0AHandle the null case: test for null, or '
    "use '??', '?.' or a null-check pattern.\n"
    'x FAIL  1 blocking * 0 advisory * 1 of 2 files\n',
  ),
};

void main() {
  for (final command in ['check', 'gate']) {
    test('$command names the reporters there are when it is asked for one '
        'there is not', () async {
      final root = await _project();

      final run = await runProgram(root, [command, '--reporter', 'teletype']);

      expect(run.exitCode, 2);
      expect(run.out, isEmpty);
      expect(
        run.err,
        startsWith(
          'No reporter is named `teletype`. The reporters are: console, '
          'json, sarif, gitlab, github.',
        ),
      );
    });

    for (final MapEntry(key: reporter, value: expectReport)
        in _reporters.entries) {
      group('$command --reporter $reporter', () {
        test('writes the report to standard output and exits with the '
            'exit code of the verdict', () async {
          final root = await _project();

          final run = await runProgram(root, [command, '--reporter', reporter]);

          expect(run.exitCode, 1);
          expect(run.err, isEmpty);
          expectReport(run.out);
        });

        test('writes the same report to the file the option names, and '
            'nothing to standard output', () async {
          final root = await _project();

          final run = await runProgram(root, [
            command,
            '--reporter',
            '$reporter:build/reports/assay.report',
          ]);

          expect(run.exitCode, 1);
          expect(run.out, isEmpty);
          expectReport(
            File(
              p.join(root, 'build', 'reports', 'assay.report'),
            ).readAsStringSync(),
          );
        });
      });
    }
  }
}
