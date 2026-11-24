/// The gate and the baseline where the change breaks the pubspec for a
/// moment, on a fixture project with both engines for real: assay's own
/// engine, with the cross-file checks after it, and the real standard
/// analysis command with assay's plugin loaded by the analysis server.
///
/// The fixture is an application marked `publish_to: none` whose
/// `lib/greetings.dart` declares `oldGreeting`, which nothing calls. Read
/// as a publishable package, `lib/greetings.dart` would be a public library
/// and `oldGreeting` its API, which `unused_code` does not report. Each
/// test judges a copy of it in a temporary directory outside the project.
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
import '../support/listed_change.dart';
import '../support/throwaway_repository.dart';

/// The setup of a run with the real standard analysis command.
final _real = RunSetup(secondEngine: (rules) => SecondEngine(rules: rules));

/// A copy of the fixture with its packages resolved, deleted when the test
/// is over. It is named apart from the copy of the tests of the gate with
/// the cross-file checks, whose file runs beside this one.
Future<String> _copy() =>
    copyOfFixture('cross_file_project', name: 'cross_file_project_pubspec');

/// Runs the command-line program with [arguments] in the project at
/// [root], with the real standard analysis command.
Future<({int exitCode, String out, String err})> _program(
  String root,
  List<String> arguments,
) => runProgram(root, arguments, setup: _real);

/// Runs `gate --scope changed` in the project at [root] on the change
/// since its mark, with the JSON reporter.
Future<GateRunOutcome> _ofChange(String root) => runGate(root, [
  '--scope',
  'changed',
  ...changeOptions(root),
  '--reporter',
  'json',
], setup: _real);

/// The entries of the baseline of the project at [root], each as
/// `<rule> <file>`.
List<String> _entriesOf(String root) => [
  for (final entry in Baseline.parse(
    File(p.join(root, Baseline.fileName)).readAsStringSync(),
  ).entries)
    '${entry.rule} ${entry.file}',
];

/// Expects that [run] passed with no violation that is not in the
/// baseline.
void _expectPassed(GateRunOutcome run) {
  expect(run.exitCode, 0, reason: run.err);
  expect(run.result?['verdict'], 'pass');
  expect([
    for (final violation
        in run.result?['violations'] as List<Object?>? ?? const [])
      if (violation case {'inBaseline': false}) violation,
  ], isEmpty);
}

/// The pubspec of the fixture with a line that is not valid YAML, as an
/// edit in progress may leave it.
String _broken(String pubspec) => '$pubspec\ndev_dependencies: [\n';

void main() {
  group('gate --scope changed, where the change makes the pubspec not '
      'valid YAML for a moment, in a throwaway repository,', () {
    test('keeps the entry of unused_code in the baseline, passes, says why '
        'in the full report, and passes once the pubspec is whole '
        'again', () async {
      final root = await _copy();
      writeFile(root, '.gitignore', '.dart_tool/\n');
      await _program(root, ['baseline', 'update', '--add']);
      final before = _entriesOf(root);
      final repository = ThrowawayRepository.at(root)..commit();
      await startChange(root);
      final pubspec = File(p.join(root, 'pubspec.yaml')).readAsStringSync();

      repository.write('pubspec.yaml', _broken(pubspec));
      final broken = await _ofChange(root);
      final afterBroken = _entriesOf(root);
      final report = fullReportOf(
        root,
        '.dart_tool/assay/reports/gate-changed.txt',
      ).replaceAll('\n', ' ');
      repository.write('pubspec.yaml', pubspec);
      final whole = await _ofChange(root);

      expect(before, ['unused_code lib/greetings.dart']);
      expect(afterBroken, before);
      _expectPassed(broken);
      expect(
        report,
        contains(
          'Cross-file checks: `pubspec.yaml` is not valid YAML, so it is not '
          'known whether its package is published',
        ),
      );
      expect(_entriesOf(root), before);
      _expectPassed(whole);
    });
  });

  group('baseline update, where the pubspec is not valid YAML,', () {
    test('keeps the entry of unused_code, and cross-file says why it '
        'reports nothing in the package', () async {
      final root = await _copy();
      await _program(root, ['baseline', 'update', '--add']);
      final before = _entriesOf(root);
      final pubspec = File(p.join(root, 'pubspec.yaml'));
      pubspec.writeAsStringSync(_broken(pubspec.readAsStringSync()));

      final updated = await _program(root, ['baseline', 'update']);
      final crossFile = await _program(root, ['cross-file']);

      expect(updated.exitCode, 0, reason: updated.err);
      expect(_entriesOf(root), before);
      expect(
        crossFile.out.replaceAll(RegExp(r'\s+'), ' '),
        allOf(
          contains('Not checked'),
          contains('`pubspec.yaml` is not valid YAML'),
          isNot(contains('oldGreeting')),
        ),
      );
    });
  });
}
