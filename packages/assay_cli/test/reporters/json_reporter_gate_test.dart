import 'dart:convert';

import 'package:assay_cli/assay_cli.dart';
import 'package:test/test.dart';

import '../support/gate_inputs.dart';
import '../support/json_values.dart';
import '../support/violations.dart';

Map<String, Object?> _decoded(AssayResult result) =>
    jsonDecode(const JsonReporter().report(result)) as Map<String, Object?>;

void main() {
  group('the JSON reporter, for a result of the gate at turn end,', () {
    final known = violationIn('lib/a.dart', line: 3);
    final outcome = decideGate(
      InputParts(
        files: [judged('lib/a.dart'), notJudged('lib/broken.dart')],
        changedFiles: ['lib/a.dart', 'lib/broken.dart'],
        compileErrors: [compileErrorIn('lib/broken.dart')],
        violations: [
          known,
          violationIn(
            'lib/a.dart',
            line: 4,
            of: const Reported(fixAvailable: true),
          ),
          advisoryIn('lib/a.dart'),
        ],
        baseline: baselineWith(known: [known], added: 2),
        newSuppressions: [newSuppressionIn('lib/a.dart')],
        wholeProject: WholeProjectResults(
          violations: [crossFileIn('lib/untouched.dart')],
          compileErrors: [compileErrorIn('lib/elsewhere.dart')],
        ),
      ).input,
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
        {
          'path': 'lib/a.dart',
          'changed': true,
          'status': 'judged',
          'notJudgedBecause': <String>[],
        },
        {
          'path': 'lib/broken.dart',
          'changed': true,
          'status': 'not_judged',
          'notJudgedBecause': ['compile_error'],
        },
        {
          'path': 'lib/elsewhere.dart',
          'changed': false,
          'status': 'not_judged',
          'notJudgedBecause': ['compile_error'],
        },
        {
          'path': 'lib/untouched.dart',
          'changed': false,
          'status': 'judged',
          'notJudgedBecause': <String>[],
        },
      ]);
    });

    test('says of each violation whether it has a fix', () {
      expect(
        [
          for (final violation in jsonList(written['violations']))
            jsonObject(violation)['fixAvailable'],
        ],
        [false, true, false, false],
      );
    });

    test('says of each suppression whether it is a new suppression', () {
      final added = newSuppressionIn('lib/a.dart', justified: false);
      final written = _decoded(
        decideGate(
          InputParts(
            files: [judged('lib/a.dart')],
            changedFiles: ['lib/a.dart'],
            suppressions: [
              recorded(newSuppressionIn('lib/a.dart', line: 4)),
              recorded(added),
            ],
            newSuppressions: [added],
          ).input,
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

    test('lists the configuration changes of the change, each with its key '
        'and its value before and after, and none where there is none', () {
      final changed = _decoded(
        decideGate(
          InputParts(
            files: [judged('lib/a.dart')],
            changedFiles: ['lib/a.dart'],
            configurationChanges: const [
              ruleSwitchedOff,
              ConfigurationChange(
                key: 'assay.exclude',
                before: ['**/*.g.dart'],
                after: ['**/*.g.dart', 'lib/legacy/**'],
              ),
              ConfigurationChange(key: 'preset', before: null, after: 'core'),
            ],
          ).input,
        ).result,
      );

      expect(changed['configurationChanges'], [
        {
          'key': 'assay.rules.avoid_dynamic.enabled',
          'before': true,
          'after': false,
        },
        {
          'key': 'assay.exclude',
          'before': ['**/*.g.dart'],
          'after': ['**/*.g.dart', 'lib/legacy/**'],
        },
        {'key': 'preset', 'before': null, 'after': 'core'},
      ]);
      expect(changed['verdict'], 'pass');
      expect(written['configurationChanges'], isEmpty);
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
        'change',
        'newSuppressions',
        'baselineGrowth',
        'crossFilePass',
        'notes',
        'warnings',
      ]);
    });

    test('says that nothing is to be handed over when the gate passes '
        'with nothing new', () {
      final passing = _decoded(
        decideGate(
          InputParts(
            files: [judged('lib/a.dart')],
            changedFiles: ['lib/a.dart'],
          ).input,
        ).result,
      );

      expect(passing['verdict'], 'pass');
      expect(passing['failedBecause'], isEmpty);
      expect(jsonObject(passing['message'])['deliver'], isFalse);
    });
  });

  group('the JSON reporter, for a result of the gate judged against a '
      'baseline,', () {
    final known = violationIn('lib/old.dart', line: 3);
    final crossFile = crossFileIn('lib/untouched.dart');
    Map<String, Object?> written(ResultScope scope) => _decoded(
      decideGate(
        InputParts(
          scope: scope,
          files: [judged('lib/old.dart')],
          changedFiles: ['lib/old.dart'],
          violations: [known, violationIn('lib/old.dart', line: 4)],
          baseline: baselineWith(known: [known, crossFile]),
          wholeProject: WholeProjectResults(violations: [crossFile]),
        ).input,
      ).result.withBaseline(
        ResultBaseline(
          file: 'assay_baseline.json',
          size: 2,
          removedNow: 1,
          growth: const [],
          known: [known.fingerprint, crossFile.fingerprint],
        ),
      ),
    );
    List<Object?> baselineOfEach(Map<String, Object?> result) => [
      for (final violation in jsonList(result['violations']))
        jsonObject(violation)['baseline'],
    ];

    test('says of each violation of the project judgement whether the '
        'baseline knows it, and writes the state of the baseline', () {
      final project = written(ResultScope.project);

      expect(baselineOfEach(project), ['known', 'new', 'known']);
      expect(project['baseline'], {
        'file': 'assay_baseline.json',
        'size': 2,
        'removedNow': 1,
        'growth': isEmpty,
      });
      expect(project['summary'], containsPair('inBaseline', 2));
    });

    test('writes null for a violation of a rule at turn end, where the '
        'baseline does not apply to it, and says it of a result of a '
        'cross-file check, where it does', () {
      final changed = written(ResultScope.changed);

      expect(baselineOfEach(changed), [null, null, 'known']);
      expect(changed['baseline'], containsPair('removedNow', 1));
    });
  });

  test('the JSON reporter writes neither a message nor a report path for '
      'a result that is not one of the gate', () {
    final written = _decoded(
      AssayResult(
        command: 'check',
        scope: ResultScope.project,
        configuration: const InputParts().input.analysis.configuration,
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
