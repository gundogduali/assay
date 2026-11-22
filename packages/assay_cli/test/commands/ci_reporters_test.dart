/// The reporters for the platforms of continuous integration, as `check`
/// and `gate` are asked for them with the `--reporter` option. What each
/// writes for a result is in the tests of the reporter itself.
library;

import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:test/test.dart';

import '../support/gate_runs.dart';
import '../support/temporary_project.dart';

/// A project with one violation of the blocking rule
/// `avoid_non_null_assertion`, at `lib/violating.dart:1:35`.
Future<String> _project() => temporaryProject({
  'analysis_options.yaml': adoptsCore,
  'lib/violating.dart': assertion,
  'lib/clean.dart': 'int one() => 1;\n',
});

/// The two commands that judge, each as the arguments that run it.
const _commands = {
  'check': ['check'],
  'gate': ['gate'],
};

void main() {
  for (final MapEntry(key: command, value: arguments) in _commands.entries) {
    group('$command, asked for the GitLab reporter,', () {
      test('writes the code quality report to standard output and exits '
          'with the exit code of the verdict', () async {
        final root = await _project();

        final run = await runProgram(root, [
          ...arguments,
          '--reporter',
          'gitlab',
        ]);

        expect(run.exitCode, 1);
        expect(run.err, isEmpty);
        expect(jsonDecode(run.out), [
          {
            'description': contains("The '!' operator"),
            'check_name': 'avoid_non_null_assertion',
            'fingerprint': hasLength(64),
            'severity': 'major',
            'location': {
              'path': 'lib/violating.dart',
              'lines': {'begin': 1},
            },
          },
        ]);
      });

      test('writes the report to the file the option names, and nothing '
          'to standard output', () async {
        final root = await _project();

        final run = await runProgram(root, [
          ...arguments,
          '--reporter',
          'gitlab:build/reports/code-quality.json',
        ]);

        expect(run.exitCode, 1);
        expect(run.out, isEmpty);
        expect(
          jsonDecode(
            File(
              p.join(root, 'build', 'reports', 'code-quality.json'),
            ).readAsStringSync(),
          ),
          [containsPair('check_name', 'avoid_non_null_assertion')],
        );
      });
    });
  }
}
