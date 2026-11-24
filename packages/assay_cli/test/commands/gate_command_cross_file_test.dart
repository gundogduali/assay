/// The cross-file checks in the gate and in the baseline, on a fixture
/// project with both engines for real: assay's own engine, with the
/// cross-file checks after it, and the real standard analysis command with
/// assay's plugin loaded by the analysis server.
///
/// The fixture is an application: `lib/main.dart` calls `greet` and
/// `farewell` of `lib/greetings.dart`, which declares `oldGreeting` as well,
/// which nothing calls. Each test judges a copy of it in a temporary
/// directory outside the project, as it is or as a throwaway repository.
///
/// These tests are slow: they start the standard analysis command, and the
/// analysis server compiles assay's plugin when it sees the copy first.
@Tags(['slow'])
library;

import 'dart:io';

import 'package:assay_cli/assay_cli.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

import '../support/fixture_copy.dart';
import '../support/gate_runs.dart';
import '../support/json_values.dart';
import '../support/listed_change.dart';
import '../support/throwaway_repository.dart';

/// `lib/main.dart` once the change has removed the last call of
/// `farewell`, which `lib/greetings.dart` declares.
const _withoutFarewell =
    "import 'greetings.dart';\n"
    '\n'
    'void main() {\n'
    "  greet('world');\n"
    '}\n';

/// `lib/main.dart` once the change calls `oldGreeting` as well.
const _withOldGreeting =
    "import 'greetings.dart';\n"
    '\n'
    'void main() {\n'
    "  greet('world');\n"
    "  farewell('world');\n"
    '  oldGreeting();\n'
    '}\n';

/// What the result of `farewell` is, once nothing calls it.
const _farewellUnused =
    'advisory cross_file unused_code lib/greetings.dart:3:8';

/// What the result of `oldGreeting` is, which nothing calls.
const _oldGreetingUnused =
    'advisory cross_file unused_code lib/greetings.dart:5:8';

/// The setup of a run with the real standard analysis command.
final _real = RunSetup(secondEngine: (rules) => SecondEngine(rules: rules));

/// A copy of the fixture with its packages resolved, deleted when the test
/// is over.
Future<String> _copy() => copyOfFixture('cross_file_project');

/// Runs the command-line program with [arguments] in the project at
/// [root], with the real standard analysis command.
Future<({int exitCode, String out, String err})> _program(
  String root,
  List<String> arguments,
) => runProgram(root, arguments, setup: _real);

/// Runs `gate --scope changed` in the project at [root] on the change
/// since its mark, with the JSON reporter.
Future<GateRunOutcome> _ofChange(String root) =>
    _gate(root, ['--scope', 'changed', ...changeOptions(root)]);

/// Runs `gate` with [arguments] and the JSON reporter in the project at
/// [root].
Future<GateRunOutcome> _gate(String root, List<String> arguments) =>
    runGate(root, [...arguments, '--reporter', 'json'], setup: _real);

/// Expects that [run] passed.
void _expectPassed(GateRunOutcome run) {
  expect(run.exitCode, 0, reason: run.err);
  expect(run.result?['verdict'], 'pass');
}

/// Writes [content] to the file of the project at [root] at [file], and
/// records the touch in the change of the project.
void _writesInChange(String root, String file, String content) {
  writeFile(root, file, content);
  touched(root, file);
}

/// The files of the compile errors of [result].
List<String> _compileErrorFilesOf(Map<String, Object?>? result) => [
  for (final error in jsonObjects(result?['compileErrors']))
    jsonText(error['file']),
];

/// The entries of the baseline of the project at [root], each as
/// `<rule> <file>`.
List<String> _entriesOf(String root) => [
  for (final entry in Baseline.parse(
    File(p.join(root, Baseline.fileName)).readAsStringSync(),
  ).entries)
    '${entry.rule} ${entry.file}',
];

/// What [result], a result as the JSON reporter writes it, says of each
/// result of a cross-file check: what the baseline holds of it, and where
/// it is.
List<String> _baselineOfEach(Map<String, Object?>? result) => [
  for (final violation in result?['violations'] as List<Object?>? ?? const [])
    if (violation case {
      'source': 'cross_file',
      'rule': final String rule,
      'file': final String file,
      'baseline': final Object? baseline,
    })
      '$baseline $rule $file',
];

void main() {
  group('gate --scope changed with the cross-file checks, in a project in '
      'no repository,', () {
    test('lists the function of a file the change did not touch whose last '
        'call the change removed as new, and the dead code the baseline '
        'held before the change as known, and passes', () async {
      final root = await _copy();
      await _program(root, ['baseline', 'update', '--add']);
      await startChange(root);
      _writesInChange(root, 'lib/main.dart', _withoutFarewell);

      final run = await _ofChange(root);

      _expectPassed(run);
      expect(_entriesOf(root), ['unused_code lib/greetings.dart']);
      expect(violationsOf(run.result), [_farewellUnused, _oldGreetingUnused]);
      expect(_baselineOfEach(run.result), [
        'new unused_code lib/greetings.dart',
        'known unused_code lib/greetings.dart',
      ]);
    });

    test('reports a file that does not compile and that the change did not '
        'touch, and passes', () async {
      final root = await _copy();
      writeFile(root, 'lib/broken.dart', doesNotCompile);
      await startChange(root);
      _writesInChange(root, 'lib/main.dart', _withOldGreeting);

      final run = await _ofChange(root);

      _expectPassed(run);
      expect(_compileErrorFilesOf(run.result), contains('lib/broken.dart'));
    });

    test('does not run the cross-file checks where the change holds no '
        'file they read, and says so in the full report', () async {
      final root = await _copy();
      await startChange(root);
      _writesInChange(root, 'notes.txt', 'What is left to do.\n');

      final run = await _ofChange(root);

      _expectPassed(run);
      expect(run.result?['crossFilePass'], 'not_run');
      expect(
        fullReportOf(root, '.dart_tool/assay/reports/gate-changed.txt'),
        allOf(
          contains('Cross-file checks: not run, as the change holds no file'),
          contains('* cross-file pass not run *'),
        ),
      );
    });

    test('does not run a check that the configuration switches off', () async {
      final root = await _copy();
      writeFile(
        root,
        'analysis_options.yaml',
        '${File(p.join(root, 'analysis_options.yaml')).readAsStringSync()}'
            'assay:\n  cross_file:\n    unused_code: false\n',
      );
      await startChange(root);
      _writesInChange(root, 'lib/main.dart', _withoutFarewell);

      final run = await _ofChange(root);

      _expectPassed(run);
      expect(violationsOf(run.result), isNot(contains(_farewellUnused)));
    });
  });

  group('gate --scope changed with the cross-file checks, in a project in '
      'a throwaway repository,', () {
    test('lists the function whose last call the change removed as new, and '
        'the dead code the baseline held at the commit of the mark as '
        'known', () async {
      final root = await _copy();
      writeFile(root, '.gitignore', '.dart_tool/\n');
      await _program(root, ['baseline', 'update', '--add']);
      final repository = ThrowawayRepository.at(root)..commit();
      await startChange(root);
      repository.write('lib/main.dart', _withoutFarewell);

      final run = await _ofChange(root);

      _expectPassed(run);
      expect(_baselineOfEach(run.result), [
        'new unused_code lib/greetings.dart',
        'known unused_code lib/greetings.dart',
      ]);
    });
  });

  group('the baseline with the cross-file checks:', () {
    test('baseline update --add records the results of the cross-file '
        'checks, check leaves them, and baseline update removes one that no '
        'longer matches', () async {
      final root = await _copy();

      final added = await _program(root, ['baseline', 'update', '--add']);
      writeFile(root, 'lib/main.dart', _withOldGreeting);
      final checked = await _program(root, ['check']);
      final afterCheck = _entriesOf(root);
      final updated = await _program(root, ['baseline', 'update']);

      expect(added.exitCode, 0);
      expect(checked.exitCode, 0);
      expect(afterCheck, ['unused_code lib/greetings.dart']);
      expect(updated.exitCode, 0);
      expect(_entriesOf(root), isEmpty);
    });

    test('gate --scope project lists the results of the cross-file checks '
        'as known or new, and passes', () async {
      final root = await _copy();
      await _program(root, ['baseline', 'update', '--add']);
      writeFile(root, 'lib/main.dart', _withoutFarewell);

      final run = await _gate(root, const []);

      expect(run.exitCode, 0);
      expect(violationsOf(run.result), [_farewellUnused, _oldGreetingUnused]);
      expect(_baselineOfEach(run.result), [
        'new unused_code lib/greetings.dart',
        'known unused_code lib/greetings.dart',
      ]);
      expect(
        jsonObject(run.result?['summary']),
        allOf(containsPair('crossFile', 2), containsPair('inBaseline', 1)),
      );
    });

    test('the gate on a change removes the entry of a result that no longer '
        'matches, and that is no growth', () async {
      final root = await _copy();
      await _program(root, ['baseline', 'update', '--add']);
      await startChange(root);
      _writesInChange(root, 'lib/main.dart', _withOldGreeting);

      final run = await _ofChange(root);

      _expectPassed(run);
      expect(_entriesOf(root), isEmpty);
    });
  });
}
