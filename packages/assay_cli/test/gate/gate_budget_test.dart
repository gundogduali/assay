import 'package:assay_cli/assay_cli.dart';
import 'package:test/test.dart';

import '../support/gate_inputs.dart';
import '../support/violations.dart';

/// The lines of [text] that are the row of a violation.
List<String> _rowsOf(String text) => [
  for (final line in text.split('\n'))
    if (RegExp(r'^  \d+:\d+ ').hasMatch(line)) line,
];

/// What a part of [text] says was left out of it: the part is the one
/// whose heading starts with [heading].
int? _leftOutOf(String text, String heading) {
  final part = text
      .split('\n\n')
      .singleWhere((part) => part.startsWith(heading));
  final match = RegExp(
    r'^  \+(\d+) more in the full report$',
    multiLine: true,
  ).firstMatch(part);
  return match == null ? null : int.parse(match.group(1) ?? '');
}

/// [count] blocking violations in ten changed files, each with a message of
/// its own.
List<ResultViolation> _blocking(int count) => [
  for (var index = 0; index < count; index++)
    violationIn(
      'lib/file_${index % 10}.dart',
      line: index + 1,
      of: Reported(
        rule: 'avoid_unused_parameters',
        message:
            'The parameter `parameter_$index` of this function is not used '
            'anywhere in its body.',
        howToFix: 'Remove the parameter.',
      ),
    ),
];

/// [count] advisory violations in ten changed files, each with a long
/// message of its own.
List<ResultViolation> _advisory(int count) => [
  for (var index = 0; index < count; index++)
    advisoryIn(
      'lib/file_${index % 10}.dart',
      line: index + 1,
      of: Reported.advisory(
        message:
            'The function `function_$index` is ${100 + index} lines long, and '
            'the limit that the configuration of this project sets for a '
            'function is 60 lines, which it is over by a wide margin.',
      ),
    ),
];

final List<String> _files = [
  for (var index = 0; index < 10; index++) 'lib/file_$index.dart',
];

void main() {
  group('the budget of the message of the gate', () {
    test('is about 8,000 characters', () {
      expect(GateMessage.budget, 8000);
    });

    test('cuts the blocking violations that do not fit to a count of what '
        'was left out, and what comes after them to its counts', () {
      final text = decideGate(
        InputParts(
          files: _files.map(judged).toList(),
          changedFiles: _files,
          violations: [..._blocking(400), ..._advisory(30)],
          wholeProject: WholeProjectResults(
            violations: [
              for (var index = 0; index < 3; index++)
                crossFileIn(
                  'lib/untouched.dart',
                  line: index + 1,
                  of: Reported.crossFile(
                    message:
                        'Nothing in the whole project uses the function '
                        '`unused_$index`, which is declared here and exported '
                        'by no library that another package could read.',
                  ),
                ),
            ],
          ),
        ).input,
      ).message.text;

      expect(text.length, lessThanOrEqualTo(GateMessage.budget));
      // Most of the budget is used.
      expect(text.length, greaterThan(GateMessage.budget - 400));
      expect(text, startsWith('assay gate: FAIL - scope: changed files - '));
      expect(text, endsWith('\n\nFull report: $reportPath'));

      final shown = _rowsOf(text).length;
      expect(shown, greaterThan(20));
      expect(_leftOutOf(text, 'Blocking violations (400)'), 400 - shown);
      expect(
        text,
        contains('''

Advisory violations in changed files (30) - they do not fail the gate
  +30 more in the full report

Whole project (3) - also in files the change did not touch; they do not fail the gate
  +3 more in the full report

Full report: '''),
      );
    });

    test('leaves every part that is not empty at least its count, when '
        'each of them is too large by itself', () {
      final text = decideGate(
        InputParts(
          files: [..._files.map(judged), notJudged('lib/broken.dart')],
          changedFiles: [..._files, 'lib/broken.dart'],
          compileErrors: [
            for (var index = 0; index < 300; index++)
              compileErrorIn('lib/broken.dart', line: index + 1),
          ],
          violations: [..._blocking(300), ..._advisory(300)],
          baseline: baselineWith(added: 300),
          newSuppressions: [
            for (var index = 0; index < 300; index++)
              newSuppressionIn('lib/file_0.dart', line: index + 1),
          ],
          configurationChanges: [
            for (var index = 0; index < 300; index++)
              ConfigurationChange(
                key: 'assay.rules.rule_$index.enabled',
                before: true,
                after: false,
              ),
          ],
          wholeProject: WholeProjectResults(
            violations: [
              for (var index = 0; index < 300; index++)
                crossFileIn('lib/untouched.dart', line: index + 1),
            ],
          ),
        ).input,
      ).message.text;

      expect(text.length, lessThanOrEqualTo(GateMessage.budget));
      expect(text, startsWith('assay gate: FAIL - scope: changed files - '));
      expect(text, endsWith('\n\nFull report: $reportPath'));
      for (final heading in [
        'Compile errors (300)',
        'Blocking violations (300)',
        'Baseline growth (300)',
        'New suppressions (300)',
        'Configuration changes (300)',
        'Advisory violations in changed files (300)',
        'Whole project (300)',
      ]) {
        expect(text, contains('\n\n$heading'), reason: heading);
      }
      // The first part took the budget; each later one is its count.
      expect(_leftOutOf(text, 'Compile errors (300)'), lessThan(300));
      for (final heading in [
        'Blocking violations (300)',
        'Baseline growth (300)',
        'Advisory violations in changed files (300)',
        'Whole project (300)',
      ]) {
        expect(_leftOutOf(text, heading), 300, reason: heading);
      }
    });

    test('holds for a message of any size', () {
      for (final count in [0, 1, 20, 60, 61, 62, 63, 64, 65, 150, 1200]) {
        final text = decideGate(
          InputParts(
            files: _files.map(judged).toList(),
            changedFiles: _files,
            violations: [..._blocking(count), ..._advisory(count)],
          ).input,
        ).message.text;

        expect(
          text.length,
          lessThanOrEqualTo(GateMessage.budget),
          reason: '$count violations of each tier',
        );
        final cut =
            (count == 0 ? 0 : _leftOutOf(text, 'Blocking violations') ?? 0) +
            (count == 0 ? 0 : _leftOutOf(text, 'Advisory violations') ?? 0);
        expect(
          _rowsOf(text).length + cut,
          2 * count,
          reason: 'Every violation is listed or counted.',
        );
      }
    });

    test('cuts nothing from a message that fits', () {
      final text = decideGate(
        InputParts(
          files: _files.map(judged).toList(),
          changedFiles: _files,
          violations: [..._blocking(20), ..._advisory(5)],
        ).input,
      ).message.text;

      expect(text, isNot(contains('more in the full report')));
      expect(_rowsOf(text), hasLength(25));
    });
  });
}
