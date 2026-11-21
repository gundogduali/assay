import 'dart:convert';

import 'package:assay_cli/assay_cli.dart';
import 'package:test/test.dart';

import '../support/gate_inputs.dart';

Map<String, Object?> _decoded(AssayResult result) =>
    jsonDecode(const JsonReporter().report(result)) as Map<String, Object?>;

void main() {
  group('the JSON reporter, for a result of the gate at turn end,', () {
    final known = violationIn('lib/a.dart', line: 3);
    final outcome = decideGate(
      gateInput(
        files: [judged('lib/a.dart'), notJudged('lib/broken.dart')],
        changedFiles: ['lib/a.dart', 'lib/broken.dart'],
        compileErrors: [compileErrorIn('lib/broken.dart')],
        violations: [
          known,
          violationIn('lib/a.dart', line: 4, fixAvailable: true),
          advisoryIn('lib/a.dart'),
        ],
        baseline: baselineWith(known: [known], added: 2),
        newSuppressions: [newSuppressionIn('lib/a.dart')],
        wholeProject: WholeProjectResults(
          violations: [crossFileIn('lib/untouched.dart')],
          compileErrors: [compileErrorIn('lib/elsewhere.dart')],
        ),
      ),
    );
    final written = _decoded(outcome.result);

    test('names the command, the scope, the verdict and every way in '
        'which the gate fails', () {
      expect(written['command'], 'gate');
      expect(written['scope'], 'changed');
      expect(written['verdict'], 'fail');
      expect(written['failedBecause'], [
        'blocking_violation',
        'compile_error',
        'baseline_growth',
      ]);
    });

    test('counts what the gate found', () {
      expect(written['summary'], {
        'filesJudged': 2,
        'filesNotJudged': 2,
        'blocking': 2,
        'advisory': 2,
        'newSuppressions': 1,
        'inBaseline': 1,
        'crossFile': 1,
      });
    });

    test('says of each file whether it is a changed file', () {
      expect(written['files'], [
        {'path': 'lib/a.dart', 'changed': true, 'status': 'judged'},
        {'path': 'lib/broken.dart', 'changed': true, 'status': 'not_judged'},
        {
          'path': 'lib/elsewhere.dart',
          'changed': false,
          'status': 'not_judged',
        },
        {'path': 'lib/untouched.dart', 'changed': false, 'status': 'judged'},
      ]);
    });

    test('says of each violation whether it has a fix', () {
      expect(
        [
          for (final violation in written['violations']! as List<Object?>)
            (violation! as Map<String, Object?>)['fixAvailable'],
        ],
        [false, true, false, false],
      );
    });

    test('says of each suppression whether it is a new suppression', () {
      final added = newSuppressionIn('lib/a.dart', justified: false);
      final written = _decoded(
        decideGate(
          gateInput(
            files: [judged('lib/a.dart')],
            changedFiles: ['lib/a.dart'],
            suppressions: [
              recorded(newSuppressionIn('lib/a.dart', line: 4)),
              recorded(added),
            ],
            newSuppressions: [added],
          ),
        ).result,
      );

      expect(written['suppressions'], [
        {
          'file': 'lib/a.dart',
          'line': 4,
          'scope': 'line',
          'codes': ['assay/avoid_dynamic'],
          'justified': true,
          'new': false,
        },
        {
          'file': 'lib/a.dart',
          'line': 20,
          'scope': 'line',
          'codes': ['assay/avoid_dynamic'],
          'justified': false,
          'new': true,
        },
      ]);
      expect(written['summary'], containsPair('newSuppressions', 1));
    });

    test('carries the message with whether it is to be handed over, and '
        'the path of the full report, after the other fields', () {
      expect(written['message'], {
        'text': outcome.message.text,
        'deliver': true,
      });
      expect(written['report'], {'path': reportPath});
      expect(written.keys.skipWhile((key) => key != 'configurationChanges'), [
        'configurationChanges',
        'message',
        'report',
      ]);
    });

    test('says that nothing is to be handed over when the gate passes '
        'with nothing new', () {
      final passing = _decoded(
        decideGate(
          gateInput(
            files: [judged('lib/a.dart')],
            changedFiles: ['lib/a.dart'],
          ),
        ).result,
      );

      expect(passing['verdict'], 'pass');
      expect(passing['failedBecause'], isEmpty);
      expect((passing['message']! as Map<String, Object?>)['deliver'], isFalse);
    });
  });

  test('the JSON reporter writes neither a message nor a report path for '
      'a result that is not one of the gate', () {
    final written = _decoded(
      AssayResult(
        command: 'check',
        scope: ResultScope.project,
        configuration: gateInput().analysis.configuration,
        files: const [],
        compileErrors: const [],
        violations: const [],
        hiddenViolations: const [],
        suppressions: const [],
      ),
    );

    expect(written.keys, isNot(contains('message')));
    expect(written.keys, isNot(contains('report')));
  });
}
