import 'package:assay_cli/assay_cli.dart';
import 'package:test/test.dart';

import '../support/gate_inputs.dart';
import '../support/violations.dart';

void main() {
  group('a gate that passes', () {
    test('has nothing to hand over when nothing is reported', () {
      final outcome = decideGate(
        InputParts(
          files: [judged('lib/a.dart')],
          changedFiles: ['lib/a.dart'],
        ).input,
      );

      expect(outcome.result.verdict, Verdict.pass);
      expect(outcome.message.deliver, isFalse);
      expect(outcome.delivered, DeliveredRecord.empty);
      expect(
        outcome.message.text,
        'assay gate: PASS - scope: changed files - 0 blocking, 0 advisory, '
        '1 changed file\n'
        'Nothing new to hand over.\n'
        '\n'
        'Full report: $reportPath',
      );
    });

    test('hands over an advisory violation that is new, and nothing when '
        'the same is judged again in the session', () {
      GateInput input(DeliveredRecord delivered) => InputParts(
        files: [judged('lib/a.dart')],
        changedFiles: ['lib/a.dart'],
        violations: [advisoryIn('lib/a.dart')],
        delivered: delivered,
      ).input;

      final first = decideGate(input(DeliveredRecord.empty));
      expect(first.result.verdict, Verdict.pass);
      expect(first.message.deliver, isTrue);
      expect(first.message.text, '''
assay gate: PASS - scope: changed files - 0 blocking, 1 advisory, 1 changed file
Next: nothing is required. What follows is new in this session and does not fail the gate.

Advisory violations in changed files (1 new) - they do not fail the gate
lib/a.dart
  40:1 max_function_length: The function is 72 lines long; the limit is 60.
    fix: Split the function.

Full report: .dart_tool/assay/reports/gate-changed.txt''');

      final second = decideGate(input(first.delivered));
      expect(second.result.verdict, Verdict.pass);
      expect(second.message.deliver, isFalse);
      expect(second.message.text, isNot(contains('max_function_length')));
      expect(second.message.text, contains('Nothing new to hand over.'));
      expect(second.delivered, first.delivered);
    });

    test('hands over only what was not delivered earlier in the '
        'session', () {
      final old = advisoryIn('lib/a.dart', line: 10);
      final outcome = decideGate(
        InputParts(
          files: [judged('lib/a.dart')],
          changedFiles: ['lib/a.dart'],
          violations: [
            old,
            advisoryIn(
              'lib/a.dart',
              line: 90,
              of: const Reported.advisory(
                rule: 'no_magic_number',
                message: 'The number 42 has no name.',
                howToFix: 'Give it a name.',
              ),
            ),
          ],
          delivered: DeliveredRecord([old.fingerprint.published]),
        ).input,
      );

      expect(outcome.message.deliver, isTrue);
      expect(
        outcome.message.text,
        contains('''
Advisory violations in changed files (1 new) - they do not fail the gate
lib/a.dart
  90:1 no_magic_number: The number 42 has no name.
    fix: Give it a name.

Full report'''),
      );
      expect(outcome.message.text, isNot(contains('max_function_length')));
    });

    test('hands over a new suppression, a configuration change and a '
        'whole-project result once each', () {
      GateInput input(DeliveredRecord delivered) => InputParts(
        files: [judged('lib/a.dart')],
        changedFiles: ['lib/a.dart'],
        newSuppressions: [newSuppressionIn('lib/a.dart')],
        configurationChanges: [ruleSwitchedOff],
        wholeProject: WholeProjectResults(
          violations: [crossFileIn('lib/untouched.dart')],
          compileErrors: [compileErrorIn('lib/elsewhere.dart')],
        ),
        delivered: delivered,
      ).input;

      final first = decideGate(input(DeliveredRecord.empty));
      expect(first.result.verdict, Verdict.pass);
      expect(first.message.deliver, isTrue);
      expect(first.message.text, contains('New suppressions (1 new)'));
      expect(first.message.text, contains('Configuration changes (1 new)'));
      expect(first.message.text, contains('Whole project (2 new)'));
      expect(first.delivered.keys, hasLength(4));

      final second = decideGate(input(first.delivered));
      expect(second.message.deliver, isFalse);
      expect(second.message.text, isNot(contains('New suppressions')));
      expect(second.message.text, isNot(contains('Configuration changes')));
      expect(second.message.text, isNot(contains('Whole project')));
    });

    test('hands a configuration change over again when its value is '
        'another one', () {
      final first = decideGate(
        const InputParts(
          configurationChanges: [
            ConfigurationChange(
              key: 'assay.rules.max_function_length.max_lines',
              before: 60,
              after: 100,
            ),
          ],
        ).input,
      );
      final second = decideGate(
        InputParts(
          configurationChanges: const [
            ConfigurationChange(
              key: 'assay.rules.max_function_length.max_lines',
              before: 60,
              after: 500,
            ),
          ],
          delivered: first.delivered,
        ).input,
      );

      expect(second.message.deliver, isTrue);
      expect(second.message.text, contains('60 -> 500'));
    });

    test('says nothing of what only a failing gate says: a violation the '
        'baseline knows in the project judgement, and baseline growth '
        'there', () {
      final known = violationIn('lib/old.dart');
      final outcome = decideGate(
        InputParts(
          scope: ResultScope.project,
          files: [judged('lib/old.dart')],
          violations: [known, advisoryIn('lib/old.dart')],
          baseline: baselineWith(known: [known], added: 2),
        ).input,
      );

      expect(outcome.result.verdict, Verdict.pass);
      expect(outcome.message.deliver, isTrue);
      expect(outcome.message.text, isNot(contains('Blocking violations')));
      expect(outcome.message.text, isNot(contains('Baseline growth')));
      expect(outcome.message.text, contains('Advisory violations (1 new)'));
    });

    test('cuts what is new to the budget as well, and records what it '
        'left out as delivered', () {
      final many = [
        for (var index = 0; index < 300; index++)
          advisoryIn(
            'lib/a.dart',
            line: index + 1,
            of: Reported.advisory(
              message: 'The function `function_$index` is too long.',
            ),
          ),
      ];
      final outcome = decideGate(
        InputParts(
          files: [judged('lib/a.dart')],
          changedFiles: ['lib/a.dart'],
          violations: many,
        ).input,
      );

      expect(
        outcome.message.text.length,
        lessThanOrEqualTo(GateMessage.budget),
      );
      expect(outcome.message.text, contains('more in the full report'));
      expect(outcome.delivered.keys, {
        for (final violation in many) violation.fingerprint.published,
      });
    });
  });

  group('a gate that fails', () {
    final seen = advisoryIn('lib/a.dart');
    final suppression = newSuppressionIn('lib/a.dart');
    GateInput failing(DeliveredRecord delivered) => InputParts(
      files: [judged('lib/a.dart')],
      changedFiles: ['lib/a.dart'],
      violations: [violationIn('lib/a.dart'), seen],
      newSuppressions: [suppression],
      delivered: delivered,
    ).input;

    test('says everything again, whether or not it was delivered '
        'before', () {
      final first = decideGate(failing(DeliveredRecord.empty));
      final second = decideGate(failing(first.delivered));

      expect(second.result.verdict, Verdict.fail);
      expect(second.message.deliver, isTrue);
      expect(second.message.text, first.message.text);
      expect(
        second.message.text,
        contains('Advisory violations in changed files (1) - '),
      );
      expect(second.message.text, contains('New suppressions (1)\n'));
    });

    test('records what it reported besides what fails it, so that the '
        'gate that passes afterwards does not hand it over again', () {
      final failed = decideGate(failing(DeliveredRecord.empty));
      final fixed = decideGate(
        InputParts(
          files: [judged('lib/a.dart')],
          changedFiles: ['lib/a.dart'],
          violations: [seen],
          newSuppressions: [suppression],
          delivered: failed.delivered,
        ).input,
      );

      expect(fixed.result.verdict, Verdict.pass);
      expect(fixed.message.deliver, isFalse);
    });

    test('records as delivered what its message covered only by a count '
        'of what was left out', () {
      final advisory = [
        for (var index = 0; index < 30; index++)
          advisoryIn(
            'lib/a.dart',
            line: index + 1,
            of: Reported.advisory(
              message:
                  'The function `function_$index` is ${100 + index} lines '
                  'long, and the limit that the configuration of this project '
                  'sets for a function is 60 lines, which it is over by far.',
            ),
          ),
      ];
      final failed = decideGate(
        InputParts(
          files: [judged('lib/a.dart')],
          changedFiles: ['lib/a.dart'],
          violations: [
            for (var index = 0; index < 400; index++)
              violationIn(
                'lib/a.dart',
                line: index + 1,
                of: Reported(
                  message:
                      'The type of `variable_$index` is dynamic, so nothing '
                      'checks what is done with it.',
                ),
              ),
            ...advisory,
          ],
        ).input,
      );

      expect(
        failed.message.text,
        contains(
          'Advisory violations in changed files (30) - they do not fail the '
          'gate\n  +30 more in the full report',
        ),
      );
      expect(failed.delivered.keys, {
        for (final violation in advisory) violation.fingerprint.published,
      });

      final fixed = decideGate(
        InputParts(
          files: [judged('lib/a.dart')],
          changedFiles: ['lib/a.dart'],
          violations: advisory,
          delivered: failed.delivered,
        ).input,
      );
      expect(fixed.result.verdict, Verdict.pass);
      expect(fixed.message.deliver, isFalse);
    });

    test('keeps what was recorded in the session before', () {
      final outcome = decideGate(
        failing(DeliveredRecord(const ['delivered in an earlier turn'])),
      );

      expect(outcome.delivered.keys, contains('delivered in an earlier turn'));
      expect(outcome.delivered.keys, contains(seen.fingerprint.published));
    });
  });
}
