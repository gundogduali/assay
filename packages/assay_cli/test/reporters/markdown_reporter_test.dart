import 'package:assay_cli/assay_cli.dart';
import 'package:assay_cli/src/changes/new_lines.dart';
import 'package:assay_cli/src/coverage/coverage_ignores.dart';
import 'package:assay_cli/src/coverage/gate_coverage.dart';
import 'package:assay_cli/src/coverage/project_coverage.dart';
import 'package:assay_cli/src/result/condition_outcome.dart';
import 'package:test/test.dart';

import '../support/gate_inputs.dart';
import '../support/markdown_tables.dart';
import '../support/metric_reports.dart';
import '../support/results.dart';
import '../support/violations.dart';

String _report(AssayResult result) => const MarkdownReporter().report(result);

/// The result of the gate decided on [input].
AssayResult _gate(InputParts input) => decideGate(input.input).result;

/// [count] blocking violations in `lib/many.dart`, one on each line from 1,
/// each with [message].
List<ResultViolation> _violations(
  int count, {
  String message = 'The type is dynamic.',
}) => [
  for (var line = 1; line <= count; line++)
    violationIn(
      'lib/many.dart',
      line: line,
      of: Reported(message: message),
    ),
];

void main() {
  group('the Markdown reporter', () {
    test('writes a judgement that passes as a heading with the command and '
        'the verdict, the line of what it judged, and the table of the '
        'violations by tier', () {
      expect(
        _report(
          ResultParts(
            preset: 'core',
            rulesOn: const ['avoid_dynamic'],
            files: [judged('lib/a.dart')],
          ).result,
        ),
        '''
## assay check: PASS

Scope: whole project - preset: core - 1 rule - 1 file judged

| Violations | Blocking | Advisory |
|:--|--:|--:|
| All | 0 | 0 |
''',
      );
    });

    test('writes why a judgement fails, each reason with its name in the '
        'result schema, what to do next, the new violations apart from '
        'those the baseline knows, and lists those it does not know', () {
      expect(_report(resultAgainstBaseline()), '''
## assay check: FAIL

Scope: whole project - preset: core - 2 rules - 2 files judged

Fails because of:

- blocking violations (`blocking_violation`)

Next: fix the blocking violations, then run `assay check` again.

| Violations | Blocking | Advisory |
|:--|--:|--:|
| New | 1 | 0 |
| In the baseline | 1 | 1 |

### Violations (1)

| Place | Tier | Rule | Message |
|:--|:--|:--|:--|
| lib/new.dart:12 | blocking | avoid_dynamic | The type is dynamic. |
''');
    });

    test('counts on a change the violations in the changed files apart from '
        'the results of the cross-file checks on the whole project, lists '
        'every violation in a changed file, as the baseline does not apply '
        'there, and names the full report', () {
      expect(_report(gateResultAgainstBaseline(ResultScope.changed)), '''
## assay gate: FAIL

Scope: changed files - preset: core - 1 rule - 1 changed file

Fails because of:

- blocking violations (`blocking_violation`)

Next: fix the blocking violations, then run `assay gate --scope changed` again.

| Violations | Blocking | Advisory |
|:--|--:|--:|
| In the changed files | 2 | 0 |
| In the whole project, new | 0 | 0 |
| In the whole project, in the baseline | 0 | 1 |

### Violations (2)

| Place | Tier | Rule | Message |
|:--|:--|:--|:--|
| lib/old.dart:3 | blocking | avoid_dynamic | The type is dynamic. |
| lib/old.dart:4 | blocking | avoid_dynamic | The type is dynamic. |

Full report: `.dart_tool/assay/reports/gate-changed.txt`
''');
    });

    test('writes the project judgement of the gate against the baseline', () {
      final text = _report(gateResultAgainstBaseline(ResultScope.project));

      expect(
        text,
        startsWith('''
## assay gate: FAIL

Scope: whole project - preset: core - 1 rule - 2 files judged
'''),
      );
      expect(
        text,
        contains('''
| Violations | Blocking | Advisory |
|:--|--:|--:|
| New | 1 | 0 |
| In the baseline | 1 | 1 |

### Violations (1)
'''),
      );
      expect(
        text,
        contains(
          'Next: fix the blocking violations, then run '
          '`assay gate` again.\n',
        ),
      );
    });

    test('writes that the gate fails on the advisory violations where '
        'assay.gate.fail_on_advisory asks it to, and tells to fix them with '
        'the blocking ones', () {
      final text = _report(
        _gate(
          InputParts(
            files: [judged('lib/a.dart')],
            changedFiles: ['lib/a.dart'],
            violations: [violationIn('lib/a.dart'), advisoryIn('lib/a.dart')],
            failsOnAdvisory: true,
          ),
        ),
      );

      expect(
        text,
        contains('''
Fails because of:

- blocking violations (`blocking_violation`)
- advisory violations, as `assay.gate.fail_on_advisory` asks (`advisory_violation`)

Next: fix the blocking and the advisory violations, then run `assay gate --scope changed` again.
'''),
      );
    });

    test('lists the gate conditions with what each measured, its threshold '
        'and its status, why one was not judged, the line coverage by the '
        'report, and what to raise to pass', () {
      final coverage = GateCoverage(
        ProjectCoverage(
          report: 'coverage/lcov.info',
          files: [
            fileCoverage('lib/a.dart', coverable: 16, covered: 10),
            fileCoverage('lib/b.dart', coverable: 84, covered: 62),
          ],
          leftOut: 0,
          outsideProject: 0,
        ),
        newLines: const {'lib/a.dart': AllLinesNew()},
      );

      final text = _report(
        _gate(
          InputParts(
            files: [judged('lib/a.dart')],
            changedFiles: ['lib/a.dart'],
            conditions: [
              conditionOn(
                ConditionTarget.newLines,
                status: ConditionStatus.failed,
                lines: (covered: 10, coverable: 16),
              ),
              notJudgedOn(
                ConditionTarget.overall,
                'the coverage report is older than lib/b.dart',
                least: 70,
              ),
            ],
            coverage: coverage,
          ),
        ),
      );

      expect(
        text,
        contains('''
Fails because of:

- gate conditions that are not met (`gate_condition`)

Next: raise the coverage of the new lines to 80% (3 more lines covered), then run `assay gate --scope changed --coverage coverage/lcov.info` again.
'''),
      );
      expect(
        text,
        contains('''
### Gate conditions

| Condition | Measured | Threshold | Status |
|:--|--:|--:|:--|
| coverage on the new lines | 62.5% | at least 80% | failed |
| coverage overall | - | at least 70% | not judged: the coverage report is older than lib/b.dart |

Line coverage: 72 of 100 coverable lines ran (72.0%), 10 of 16 new ones (62.5%), by the report coverage/lcov.info.
'''),
      );
    });

    test('says that no condition is written where the gate was given a '
        'report and the configuration writes none, and has no block of the '
        'conditions where there is neither', () {
      final withReport = _report(
        _gate(
          InputParts(
            scope: ResultScope.project,
            files: [judged('lib/cart.dart')],
            coverage: GateCoverage(cartCoverage()),
          ),
        ),
      );
      final without = _report(_gate(InputParts(files: [judged('lib/a.dart')])));

      expect(
        withReport,
        contains('''
### Gate conditions

No condition is written under `assay.gate`.

Line coverage: 30 of 44 coverable lines ran (68.1%), by the report coverage/lcov.info.
'''),
      );
      expect(without, isNot(contains('Gate conditions')));
    });

    test('lists a ceiling with the most its share may reach, the '
        'duplicated code, and what to lower to pass', () {
      final text = _report(
        _gate(
          InputParts(
            files: [judged('lib/a.dart')],
            changedFiles: ['lib/a.dart'],
            conditions: failedDuplicationConditions(),
            duplication: changedDuplication(),
          ),
        ),
      );

      expect(
        text,
        contains(
          'Next: lower the duplication of the new lines to 2.5% (2 fewer '
          'duplicated lines) and lower the duplication of the project to 5% '
          '(7 fewer duplicated lines), then run `assay gate --scope changed` '
          'again.\n',
        ),
      );
      expect(
        text,
        contains('''
### Gate conditions

| Condition | Measured | Threshold | Status |
|:--|--:|--:|:--|
| duplication on the new lines | 3.0% | at most 2.5% | failed |
| duplication overall | 5.7% | at most 5% | failed |

Duplication: 57 of 1000 code lines duplicated (5.7%), 12 of 400 new ones (3.0%), in blocks of at least 100 tokens and 10 lines.
'''),
      );
    });

    test('lists the first ten new suppressions and new coverage-ignore '
        'comments by file and line, and counts the rest', () {
      final text = _report(
        _gate(
          InputParts(
            files: [judged('lib/a.dart'), judged('lib/b.dart')],
            changedFiles: ['lib/a.dart', 'lib/b.dart'],
            newSuppressions: [
              for (var line = 12; line > 0; line--)
                newSuppressionIn('lib/a.dart', line: line, justified: line > 1),
            ],
            newCoverageIgnores: [
              newCoverageIgnoreIn('lib/b.dart', line: 7),
              newCoverageIgnoreIn(
                'lib/a.dart',
                line: 3,
                kind: CoverageIgnoreKind.file,
              ),
            ],
          ),
        ),
      );

      expect(
        text,
        contains('''
### New suppressions (12)

| File | Suppression |
|:--|:--|
| lib/a.dart | 1 ignore: assay/avoid_dynamic - no justification |
| lib/a.dart | 2 ignore: assay/avoid_dynamic - justified |
'''),
      );
      expect(
        text,
        contains('''
| lib/a.dart | 10 ignore: assay/avoid_dynamic - justified |

+2 more.

### New coverage-ignore comments (2)

| File | Comment |
|:--|:--|
| lib/a.dart | 3 coverage:ignore-file |
| lib/b.dart | 7 coverage:ignore-line |
'''),
      );
    });

    test('lists the configuration errors and the compile errors, those in '
        'a file the judgement fails by first', () {
      final text = _report(
        _gate(
          InputParts(
            files: [notJudged('lib/changed.dart'), notJudged('lib/other.dart')],
            changedFiles: ['lib/changed.dart'],
            compileErrors: [
              compileErrorIn('lib/other.dart'),
              compileErrorIn('lib/changed.dart', line: 8, code: 'missing'),
            ],
          ),
        ),
      );

      expect(
        text,
        contains('''
### Compile errors (2)

| Place | Code | Message |
|:--|:--|:--|
| lib/changed.dart:8 | missing | A value of type 'String' can't be assigned to 'int'. |
| lib/other.dart:3 | invalid_assignment (not a changed file) | A value of type 'String' can't be assigned to 'int'. |
'''),
      );
      expect(
        _report(resultWithEverything()),
        contains(r'''
### Configuration errors (2)

| File | Key | Message |
|:--|:--|:--|
| analysis_options.yaml | assay.rules.avoid_dynamic.max | The rule \`avoid_dynamic\` has no rule parameter named \`max\`. |
| options/shared.yaml | - | The options file is not a map. |
'''),
      );
    });

    test('lists the entries the change added to the baseline, the '
        'configuration changes and what the person is told of the run', () {
      final decided = _gate(
        InputParts(
          files: [judged('lib/a.dart')],
          changedFiles: ['lib/a.dart'],
          baseline: baselineWith(added: 1),
          configurationChanges: const [ruleSwitchedOff],
        ),
      );
      final gate = decided.gate ?? fail('A result of the gate has its part.');
      final text = _report(
        decided.withGate(
          gate.withRun(
            GateRunFacts(
              notes: const [
                'The changed files are those git names since main.',
                '-1 is no option.',
              ],
            ),
          ),
        ),
      );

      expect(
        text,
        contains('''
### Entries added to the baseline (1)

| File | Rule | Growth record |
|:--|:--|:--|
| lib/grown_0.dart | avoid_dynamic | 2 |
'''),
      );
      expect(
        text,
        contains(r'''
### Configuration changes (1)

| Key | Before | After |
|:--|:--|:--|
| assay.rules.avoid_dynamic.enabled | true | false |

### Notes

- The changed files are those git names since main.
- \-1 is no option.
'''),
      );
    });

    test('lists the first 50 violations, those of blocking rules first, and '
        'counts the rest with where every one is listed', () {
      final check = _report(
        ResultParts(
          files: [judged('lib/a.dart'), judged('lib/many.dart')],
          violations: [advisoryIn('lib/a.dart'), ..._violations(60)],
        ).result,
      );
      final gate = _report(
        _gate(
          InputParts(
            files: [judged('lib/many.dart')],
            changedFiles: ['lib/many.dart'],
            violations: _violations(51),
          ),
        ),
      );
      final rows = tablesOf(check).last.skip(1);

      expect(check, contains('### Violations (61)\n'));
      expect(rows, hasLength(MarkdownReporter.mostViolations));
      expect(
        [for (final row in rows) row.first],
        [for (var line = 1; line <= 50; line++) 'lib/many.dart:$line'],
      );
      expect(
        check,
        endsWith('''
| lib/many.dart:50 | blocking | avoid_dynamic | The type is dynamic. |

+11 more; the console report lists every one.
'''),
      );
      expect(
        gate,
        endsWith('''
+1 more; full report: `.dart_tool/assay/reports/gate-changed.txt`
'''),
      );
    });

    test('cuts a text of a project that is longer than 500 characters, with '
        'an ellipsis', () {
      final text = _report(
        ResultParts(
          files: [judged('lib/many.dart')],
          violations: _violations(1, message: 'x' * 3000),
        ).result,
      );

      expect(tablesOf(text).last.last.last, '${'x' * 499}…');
    });

    test('holds 60,000 characters at most: the violations that do not fit '
        'are left out and counted with the rest', () {
      final text = _report(
        _gate(
          InputParts(
            files: [judged('lib/many.dart')],
            changedFiles: ['lib/many.dart'],
            // Each `@` takes 8 characters, so a row takes about 4,000.
            violations: _violations(200, message: '@' * 1000),
          ),
        ),
      );
      final shown = tablesOf(text).last.length - 1;

      expect(text.length, lessThanOrEqualTo(60000));
      expect(shown, inInclusiveRange(10, 15));
      expect(
        text,
        endsWith(
          '+${200 - shown} more; full report: '
          '`.dart_tool/assay/reports/gate-changed.txt`\n',
        ),
      );
    });

    test('cuts a document that would be longer all the same at the end of '
        'a line, and says so', () {
      final text = _report(
        ResultParts(
          configurationErrors: [
            for (var index = 0; index < 10; index++)
              ResultConfigurationError(
                file: 'options/$index.yaml',
                key: '@' * 1000,
                message: '@' * 1000,
              ),
          ],
        ).result,
      );

      expect(text.length, lessThanOrEqualTo(60000));
      expect(
        text,
        endsWith(
          ' |\n\nThe report is cut here: it would be longer than 60000 '
          'characters.\n',
        ),
      );
    });
  });

  group('a text of a project in the Markdown report', () {
    const hostile =
        r'a|b\|c`d<b>e</b>*f*_g_[h](i)~j~$k$ @someone #12 l_m &amp; GH-34 '
        'gh-5 https://github.com/o/r/issues/6 www.github.com/o/r/pull/7 ';
    const everywhere = '$hostile\x1B[2J\nend';

    AssayResult hostileResult() {
      final decided = _gate(
        InputParts(
          files: [judged('lib/$everywhere.dart')],
          changedFiles: ['lib/$everywhere.dart'],
          violations: [
            violationIn(
              'lib/$everywhere.dart',
              of: const Reported(rule: 'rule_$everywhere', message: everywhere),
            ),
          ],
          newSuppressions: [
            newSuppressionIn('lib/$everywhere.dart', code: everywhere),
          ],
          newCoverageIgnores: [newCoverageIgnoreIn('lib/$everywhere.dart')],
          configurationChanges: const [
            ConfigurationChange(
              key: 'assay.rules.$everywhere',
              before: everywhere,
              after: null,
            ),
          ],
          baseline: baselineWith(added: 1),
          conditions: [
            notJudgedOn(ConditionTarget.overall, 'older than $everywhere'),
          ],
        ),
      );
      final gate = decided.gate ?? fail('A result of the gate has its part.');
      return decided.withGate(
        gate.withRun(GateRunFacts(notes: const [everywhere])),
      );
    }

    test('breaks no table: every row has as many cells as the heading of '
        'its table, and no cell holds markup', () {
      final tables = tablesOf(_report(hostileResult()));

      expect(tables, hasLength(7));
      for (final table in tables) {
        for (final row in table) {
          expect(row, hasLength(table.first.length), reason: '$row');
          row.forEach(shownText);
        }
      }
    });

    test('is shown as the text it is, with every character a terminal acts '
        'on in a form that is seen, and neither mentions a person nor '
        'refers to an issue', () {
      final text = _report(hostileResult());
      final seen = printable(everywhere);
      final violations = tablesOf(text).last;
      final note = text
          .split('\n')
          .firstWhere((line) => line.startsWith('- a'));

      expect(shownText(violations.last.last), seen);
      expect(shownText(violations.last.first), 'lib/$seen.dart:12');
      expect(shownText(note.substring(2)), seen);
      expect(text, isNot(contains('@someone')));
      expect(text, isNot(contains('#12')));
      expect(text, isNot(contains(RegExp('gh-[0-9]', caseSensitive: false))));
      expect(text, isNot(contains('://github.com/o/r/issues/6')));
      expect(text, isNot(contains('www.github.com/o/r/pull/7')));
      expect(text, isNot(contains(RegExp(r'(?<!\\)<'))));
    });

    test('is written as code where the report writes code, between more '
        'backticks than it holds', () {
      final decided = _gate(
        InputParts(
          files: [judged('lib/a.dart')],
          changedFiles: ['lib/a.dart'],
          violations: [violationIn('lib/a.dart')],
        ),
      );
      final gate = decided.gate ?? fail('A result of the gate has its part.');
      final text = _report(
        decided.withGate(
          GateDetails(
            failedBecause: gate.failedBecause,
            inBaseline: const [],
            baselineGrowth: const [],
            growthRecords: const [],
            newSuppressions: const [],
            newCoverageIgnores: const [],
            configurationChanges: const [],
            reportPath: 'reports/a ``b`` c.txt',
          ),
        ),
      );

      expect(text, endsWith('Full report: ```reports/a ``b`` c.txt```\n'));
    });
  });
}
