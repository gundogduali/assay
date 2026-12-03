import 'dart:convert';

import 'package:assay_cli/assay_cli.dart';
import 'package:assay_cli/src/result/condition_outcome.dart';
import 'package:test/test.dart';

import '../support/gate_inputs.dart';
import '../support/results.dart';
import '../support/violations.dart';

/// The lines that the GitHub reporter writes for [result].
List<String> _lines(AssayResult result) =>
    const LineSplitter().convert(const GithubReporter().report(result));

/// The workflow command of [line] with its properties, without its text.
String _commandOf(String line) => '::${line.split('::').elementAt(1)}';

void main() {
  group('the GitHub reporter', () {
    test('writes one workflow command for each compile error and each '
        'violation, with the file, the line, the column and the rule as '
        'the title, and closes with the verdict and the totals', () {
      final text = const GithubReporter().report(
        ResultParts(
          files: [judged('lib/a.dart'), notJudged('lib/broken.dart')],
          compileErrors: [compileErrorIn('lib/broken.dart')],
          violations: [violationIn('lib/a.dart'), advisoryIn('lib/a.dart')],
        ).result,
      );

      expect(text, '''
::error file=lib/broken.dart,line=3,col=15,title=invalid_assignment::A value of type 'String' can't be assigned to 'int'.
::error file=lib/a.dart,line=12,col=9,title=avoid_dynamic::The type is dynamic.%0AName the type.
::notice file=lib/a.dart,line=40,col=1,title=max_function_length::The function is 72 lines long; the limit is 60.%0ASplit the function.
x FAIL  1 blocking * 1 advisory * 1 of 1 file * 1 not judged
''');
    });

    test('writes error for a compile error and a violation of a blocking '
        'rule, and notice for a violation of an advisory rule', () {
      final lines = _lines(
        ResultParts(
          files: [judged('lib/a.dart'), notJudged('lib/broken.dart')],
          compileErrors: [compileErrorIn('lib/broken.dart')],
          violations: [
            violationIn('lib/a.dart'),
            advisoryIn('lib/a.dart'),
            violationIn(
              'lib/a.dart',
              line: 50,
              of: const Reported(
                rule: 'unawaited_futures',
                source: ViolationSource.sdk,
              ),
            ),
            crossFileIn('lib/a.dart'),
          ],
        ).result,
      );

      expect(
        [for (final line in lines.take(5)) line.split(' ').first],
        ['::error', '::error', '::error', '::notice', '::notice'],
      );
    });

    test('writes what makes a judgement fail first, because the platform '
        'shows a limited number of annotations: the compile errors, then '
        'the violations of blocking rules, then those of advisory rules, '
        'each kind in the order of the result', () {
      final lines = _lines(
        ResultParts(
          files: [
            judged('lib/a.dart'),
            judged('lib/b.dart'),
            notJudged('lib/broken.dart'),
          ],
          compileErrors: [compileErrorIn('lib/broken.dart')],
          violations: [
            advisoryIn('lib/a.dart'),
            violationIn('lib/a.dart', line: 60),
            advisoryIn('lib/b.dart'),
            violationIn('lib/b.dart', line: 7),
          ],
        ).result,
      );

      expect(
        [for (final line in lines) line.split(',title=').first],
        [
          '::error file=lib/broken.dart,line=3,col=15',
          '::error file=lib/a.dart,line=60,col=9',
          '::error file=lib/b.dart,line=7,col=9',
          '::notice file=lib/a.dart,line=40,col=1',
          '::notice file=lib/b.dart,line=40,col=1',
          'x FAIL  2 blocking * 2 advisory * 2 of 2 files * 1 not judged',
        ],
      );
    });

    test('writes every violation of a result judged against a baseline, '
        'those the baseline knows after the others of their tier, marked '
        'in the title and as a notice whatever their tier, since they '
        'make no judgement fail, and counts them apart in the closing '
        'line', () {
      final known = violationIn('lib/old.dart', line: 3);
      final knownAdvisory = advisoryIn('lib/old.dart');
      final lines = _lines(
        ResultParts(
          files: [judged('lib/old.dart'), judged('lib/new.dart')],
          violations: [
            known,
            knownAdvisory,
            violationIn('lib/new.dart'),
            advisoryIn('lib/new.dart'),
          ],
          baseline: ResultBaseline(
            file: 'assay_baseline.json',
            size: 2,
            removedNow: 0,
            growth: const [],
            known: [known.fingerprint, knownAdvisory.fingerprint],
          ),
        ).result,
      );

      expect(
        [for (final line in lines.take(4)) _commandOf(line), lines.last],
        [
          '::error file=lib/new.dart,line=12,col=9,title=avoid_dynamic',
          '::notice file=lib/old.dart,line=3,col=9,'
              'title=avoid_dynamic (in the baseline)',
          '::notice file=lib/new.dart,line=40,col=1,title=max_function_length',
          '::notice file=lib/old.dart,line=40,col=1,'
              'title=max_function_length (in the baseline)',
          'x FAIL  1 blocking * 1 advisory * 1 of 2 files * 2 in the baseline',
        ],
      );
    });

    test('writes a blocking violation that the baseline knows as an error '
        'on a change, unmarked, where it is in a changed file and fails '
        'the gate like any other, and marks a result of a cross-file '
        'check that the baseline knows', () {
      final result = gateResultAgainstBaseline(ResultScope.changed);
      final lines = _lines(result);

      expect(result.failedBecause, [FailureReason.blockingViolation]);
      expect(lines, hasLength(4));
      expect(
        [for (final line in lines.take(3)) _commandOf(line), lines.last],
        [
          '::error file=lib/old.dart,line=3,col=9,title=avoid_dynamic',
          '::error file=lib/old.dart,line=4,col=9,title=avoid_dynamic',
          '::notice file=lib/untouched.dart,line=5,col=1,'
              'title=unused_code (in the baseline)',
          'x FAIL  2 blocking * 0 advisory * 1 of 2 files * 1 in the baseline',
        ],
      );
    });

    test('writes every violation of the project judgement of the gate, a '
        'blocking one that the baseline knows as a notice', () {
      final lines = _lines(gateResultAgainstBaseline(ResultScope.project));

      expect(lines, hasLength(4));
      expect(
        [for (final line in lines.take(3)) _commandOf(line), lines.last],
        [
          '::error file=lib/old.dart,line=4,col=9,title=avoid_dynamic',
          '::notice file=lib/old.dart,line=3,col=9,'
              'title=avoid_dynamic (in the baseline)',
          '::notice file=lib/untouched.dart,line=5,col=1,'
              'title=unused_code (in the baseline)',
          'x FAIL  1 blocking * 0 advisory * 1 of 2 files * 2 in the baseline',
        ],
      );
    });

    test('writes an advisory violation that fails the gate as an error, '
        'after the blocking ones, where assay.gate.fail_on_advisory is '
        'true: one the baseline does not know in the project judgement, and '
        'a whole-project result and one the baseline knows as a notice', () {
      final known = advisoryIn('lib/old.dart');
      final lines = _lines(
        decideGate(
          InputParts(
            scope: ResultScope.project,
            files: [judged('lib/old.dart'), judged('lib/new.dart')],
            violations: [
              known,
              advisoryIn('lib/new.dart'),
              violationIn('lib/new.dart'),
            ],
            baseline: baselineWith(known: [known]),
            wholeProject: WholeProjectResults(
              violations: [crossFileIn('lib/untouched.dart')],
            ),
            failsOnAdvisory: true,
          ).input,
        ).result.withBaseline(
          ResultBaseline(
            file: 'assay_baseline.json',
            size: 1,
            removedNow: 0,
            growth: const [],
            known: [known.fingerprint],
          ),
        ),
      );

      expect(
        [for (final line in lines.take(4)) _commandOf(line)],
        [
          '::error file=lib/new.dart,line=12,col=9,title=avoid_dynamic',
          '::error file=lib/new.dart,line=40,col=1,title=max_function_length',
          '::notice file=lib/untouched.dart,line=5,col=1,title=unused_code',
          '::notice file=lib/old.dart,line=40,col=1,'
              'title=max_function_length (in the baseline)',
        ],
      );
    });

    test('writes no error for a result that passes because the baseline '
        'knows every blocking violation of it', () {
      final known = violationIn('lib/old.dart', line: 3);
      final result = ResultParts(
        files: [judged('lib/old.dart')],
        violations: [known, advisoryIn('lib/old.dart')],
        baseline: ResultBaseline(
          file: 'assay_baseline.json',
          size: 1,
          removedNow: 0,
          growth: const [],
          known: [known.fingerprint],
        ),
      ).result;

      expect(result.verdict, Verdict.pass);
      expect(_lines(result), [
        '::notice file=lib/old.dart,line=3,col=9,'
            'title=avoid_dynamic (in the baseline)::'
            'The type is dynamic.%0AName the type.',
        '::notice file=lib/old.dart,line=40,col=1,title=max_function_length::'
            'The function is 72 lines long; the limit is 60.%0A'
            'Split the function.',
        'ok PASS  0 blocking * 1 advisory * 1 of 1 file * 1 in the baseline',
      ]);
    });

    test('writes a compile error as a notice, marked in the title and '
        'after the errors, where the judgement does not fail by its file: '
        'on a change, in a file that is not a changed file', () {
      final result = decideGate(
        InputParts(
          files: [judged('lib/new.dart')],
          changedFiles: ['lib/new.dart'],
          violations: [advisoryIn('lib/new.dart')],
          wholeProject: WholeProjectResults(
            compileErrors: [compileErrorIn('lib/untouched.dart')],
          ),
        ).input,
      ).result;
      final failing = decideGate(
        InputParts(
          files: [judged('lib/new.dart'), notJudged('lib/broken.dart')],
          changedFiles: ['lib/new.dart', 'lib/broken.dart'],
          compileErrors: [compileErrorIn('lib/broken.dart')],
          violations: [violationIn('lib/new.dart')],
          wholeProject: WholeProjectResults(
            compileErrors: [compileErrorIn('lib/untouched.dart')],
          ),
        ).input,
      ).result;

      expect(result.verdict, Verdict.pass);
      expect(_lines(result), [
        '::notice file=lib/untouched.dart,line=3,col=15,'
            'title=invalid_assignment (not a changed file)::'
            "A value of type 'String' can't be assigned to 'int'.",
        '::notice file=lib/new.dart,line=40,col=1,title=max_function_length::'
            'The function is 72 lines long; the limit is 60.%0A'
            'Split the function.',
        'ok PASS  0 blocking * 1 advisory * 1 of 1 file * 1 not judged',
      ]);
      expect(
        [for (final line in _lines(failing).take(3)) _commandOf(line)],
        [
          '::error file=lib/broken.dart,line=3,col=15,title=invalid_assignment',
          '::error file=lib/new.dart,line=12,col=9,title=avoid_dynamic',
          '::notice file=lib/untouched.dart,line=3,col=15,'
              'title=invalid_assignment (not a changed file)',
        ],
      );
    });

    test('writes a compile error of the project judgement of the gate as '
        'an error whichever file it is in', () {
      final result = decideGate(
        InputParts(
          scope: ResultScope.project,
          files: [judged('lib/new.dart'), notJudged('lib/untouched.dart')],
          compileErrors: [compileErrorIn('lib/untouched.dart')],
        ).input,
      ).result;

      expect(result.failedBecause, [FailureReason.compileError]);
      expect(_commandOf(_lines(result).first), startsWith('::error '));
    });

    test('closes with totals that agree with what it wrote: as many '
        'errors as the closing line counts blocking violations, and as '
        'many notices as it counts advisory ones and ones in the baseline '
        'together, of which as many are marked as in the baseline as it '
        'counts there', () {
      final results = [
        ResultParts(
          files: [judged('lib/a.dart')],
          violations: [
            violationIn('lib/a.dart'),
            violationIn('lib/a.dart', line: 60),
            advisoryIn('lib/a.dart'),
          ],
        ).result,
        resultAgainstBaseline(),
        gateResultAgainstBaseline(ResultScope.project),
        gateResultAgainstBaseline(ResultScope.changed),
        _failingConditions(compiles: true),
      ];
      final totals = RegExp(
        r' (\d+) blocking \* (\d+) advisory \* \d+ of \d+ files?'
        r'(?: \* \d+ not judged)?(?: \* (\d+) in the baseline)?'
        r'(?: \* (\d+) failed gate conditions?)?$',
      );

      for (final result in results) {
        final lines = _lines(result);
        final total =
            totals.firstMatch(lines.last) ??
            fail('Not a line of totals: ${lines.last}');
        int written(String command) =>
            lines.where((line) => line.startsWith('::$command ')).length;
        int counted(int group) => int.parse(total[group] ?? '0');

        expect(written('error'), counted(1) + counted(4));
        expect(written('notice'), counted(2) + counted(3));
        expect(
          lines.where((line) => line.contains(' (in the baseline)::')).length,
          counted(3),
        );
      }
    });

    test('writes an error for each gate condition that failed, with the '
        'title gate condition and no file, before the compile errors and '
        'the violations, and counts them in the closing line', () {
      final lines = _lines(_failingConditions());

      expect(lines, [
        '::error title=gate condition::coverage on the new lines is '
            '62.5%25, below the 80%25 the condition asks for: raise the '
            'coverage of the new lines to 80%25 (3 more lines covered).',
        '::error title=gate condition::coverage overall is 69.9%25, below '
            'the 70%25 the condition asks for: raise the coverage of the '
            'project to 70%25 (1 more line covered).',
        '::error file=lib/broken.dart,line=3,col=15,'
            "title=invalid_assignment::A value of type 'String' can't be "
            "assigned to 'int'.",
        '::error file=lib/a.dart,line=12,col=9,title=avoid_dynamic::'
            'The type is dynamic.%0AName the type.',
        'x FAIL  1 blocking * 0 advisory * 1 of 1 file * 1 not judged * '
            '2 failed gate conditions',
      ]);
    });

    test('writes an error of no file where the baseline grew, also where '
        'nothing else fails the gate, and counts the entries in the closing '
        'line', () {
      final result = decideGate(
        InputParts(
          files: [judged('lib/a.dart')],
          changedFiles: ['lib/a.dart'],
          baseline: baselineWith(added: 2),
        ).input,
      ).result;

      expect(result.failedBecause, [FailureReason.baselineGrowth]);
      expect(_lines(result), [
        '::error title=baseline growth::2 '
            'entries were added to the baseline: remove them, and fix the '
            'violations they stand for.',
        'x FAIL  0 blocking * 0 advisory * 0 of 1 file * 2 entries added to '
            'the baseline',
      ]);
    });

    test('writes an error for a ceiling that failed, with the share above '
        'what the condition allows and how far to lower it', () {
      final lines = _lines(
        decideGate(
          InputParts(
            files: [judged('lib/a.dart')],
            changedFiles: ['lib/a.dart'],
            conditions: failedDuplicationConditions(),
            duplication: changedDuplication(),
          ).input,
        ).result,
      );

      expect(lines, [
        '::error title=gate condition::duplication on the new lines is '
            '3.0%25, above the 2.5%25 the condition allows: lower the '
            'duplication of the new lines to 2.5%25 (2 fewer duplicated '
            'lines).',
        '::error title=gate condition::duplication overall is 5.7%25, above '
            'the 5%25 the condition allows: lower the duplication of the '
            'project to 5%25 (7 fewer duplicated lines).',
        'x FAIL  0 blocking * 0 advisory * 0 of 1 file * 2 failed gate '
            'conditions',
      ]);
    });

    test('writes nothing for a gate condition that passed or was not '
        'judged', () {
      final lines = _lines(
        decideGate(
          InputParts(
            files: [judged('lib/a.dart')],
            changedFiles: ['lib/a.dart'],
            conditions: [
              conditionOn(
                ConditionTarget.overall,
                lines: (covered: 90, coverable: 100),
              ),
              notJudgedOn(
                ConditionTarget.newLines,
                'no coverage report was given (`--coverage`)',
              ),
            ],
          ).input,
        ).result,
      );

      expect(lines, ['ok PASS  0 blocking * 0 advisory * 0 of 1 file']);
    });

    test('writes a configuration error as an error on its options file, '
        'before everything else', () {
      final lines = _lines(
        const ResultParts(
          configurationErrors: [
            ResultConfigurationError(
              file: 'analysis_options.yaml',
              key: 'assay.rules.avoid_dynamic.max',
              message:
                  'The rule `avoid_dynamic` has no rule parameter named '
                  '`max`.',
            ),
            ResultConfigurationError(
              file: 'options/shared.yaml',
              key: null,
              message: 'The options file is not a map.',
            ),
          ],
        ).result,
      );

      expect(lines, [
        '::error file=analysis_options.yaml,title=configuration error::'
            'assay.rules.avoid_dynamic.max: The rule `avoid_dynamic` has no '
            'rule parameter named `max`.',
        '::error file=options/shared.yaml,title=configuration error::'
            'The options file is not a map.',
        'x FAIL  2 configuration errors * nothing was judged',
      ]);
    });

    test('writes the message alone where a violation has no how-to-fix '
        'text', () {
      final lines = _lines(
        ResultParts(
          files: [judged('lib/a.dart')],
          violations: [
            violationIn(
              'lib/a.dart',
              of: const Reported(
                rule: 'unawaited_futures',
                source: ViolationSource.sdk,
                message: 'Missing an await.',
                howToFix: '',
              ),
            ),
          ],
        ).result,
      );

      expect(
        lines.first,
        '::error file=lib/a.dart,line=12,col=9,title=unawaited_futures::'
        'Missing an await.',
      );
    });

    test('leaves out a violation that a suppression hides', () {
      final result = resultWithEverything();

      expect(result.hiddenViolations.single.range.startLine, 30);
      expect(
        _lines(result).where((line) => line.contains('line=30,')),
        isEmpty,
      );
    });

    test('gives a path as the result has it: relative to the project root, '
        'with forward slashes', () {
      final lines = _lines(
        ResultParts(
          files: [judged('lib/src/deep/a.dart')],
          violations: [violationIn('lib/src/deep/a.dart')],
        ).result,
      );

      expect(lines.first, startsWith('::error file=lib/src/deep/a.dart,'));
    });

    test('escapes a message as the data of a workflow command, so that a '
        'percent sign and line breaks break nothing, and a line of a '
        'message that looks like a workflow command starts no line', () {
      final lines = _lines(
        ResultParts(
          files: [judged('lib/a.dart')],
          violations: [
            violationIn(
              'lib/a.dart',
              of: const Reported(
                message:
                    '50% of "a::b", then\r\na new line\n'
                    '::error file=lib/other.dart::Not a command.',
                howToFix: 'Keep 100%.',
              ),
            ),
          ],
        ).result,
      );

      expect(lines, [
        '::error file=lib/a.dart,line=12,col=9,title=avoid_dynamic::'
            '50%25 of "a::b", then%0D%0Aa new line%0A'
            '::error file=lib/other.dart::Not a command.%0AKeep 100%25.',
        'x FAIL  1 blocking * 0 advisory * 1 of 1 file',
      ]);
    });

    test('writes a tab in a path as it is, which the format leaves as it '
        'is and has no escape for, so that the annotation names the file, '
        'and every other character a terminal acts on in a form that is '
        'seen', () {
      final lines = _lines(
        ResultParts(
          files: [judged('lib/tab\tx.dart'), judged('lib/e\x1B[2Jx.dart')],
          violations: [
            for (final file in ['lib/tab\tx.dart', 'lib/e\x1B[2Jx.dart'])
              violationIn(
                file,
                of: const Reported(message: 'A message.', howToFix: ''),
              ),
          ],
        ).result,
      );

      expect(lines.take(2), [
        startsWith('::error file=lib/tab\tx.dart,line=12,'),
        startsWith(r'::error file=lib/e\x1B[2Jx.dart,line=12,'),
      ]);
    });

    test('escapes a path and a title as a property of a workflow command, '
        'so that a comma, a colon, a percent sign and a line break end '
        'no property and no command', () {
      const file = 'lib/a,b: 100%.dart';
      final lines = _lines(
        ResultParts(
          files: [judged(file), notJudged('lib/c::d.dart')],
          compileErrors: [
            compileErrorIn('lib/c::d.dart', code: 'a,code::of\ntwo lines'),
          ],
          violations: [
            violationIn(
              file,
              of: const Reported(
                rule: 'rule,title=other::text',
                message: 'A message.',
                howToFix: '',
              ),
            ),
          ],
        ).result,
      );

      expect(lines, [
        '::error file=lib/c%3A%3Ad.dart,line=3,col=15,'
            'title=a%2Ccode%3A%3Aof%0Atwo lines::'
            "A value of type 'String' can't be assigned to 'int'.",
        '::error file=lib/a%2Cb%3A 100%25.dart,line=12,col=9,'
            'title=rule%2Ctitle=other%3A%3Atext::A message.',
        'x FAIL  1 blocking * 0 advisory * 1 of 1 file * 1 not judged',
      ]);
    });

    test('writes the closing line alone for a result with nothing to '
        'report', () {
      expect(
        const GithubReporter().report(
          ResultParts(files: [judged('lib/a.dart')]).result,
        ),
        'ok PASS  0 blocking * 0 advisory * 0 of 1 file\n',
      );
    });
  });
}

/// A result of the gate on a change that fails on two gate conditions, a
/// blocking violation and, unless [compiles] says otherwise, a changed file
/// that does not compile.
AssayResult _failingConditions({bool compiles = false}) => decideGate(
  InputParts(
    files: [judged('lib/a.dart'), if (!compiles) notJudged('lib/broken.dart')],
    changedFiles: ['lib/a.dart', 'lib/broken.dart'],
    compileErrors: [if (!compiles) compileErrorIn('lib/broken.dart')],
    violations: [violationIn('lib/a.dart')],
    conditions: [
      conditionOn(
        ConditionTarget.newLines,
        status: ConditionStatus.failed,
        lines: (covered: 10, coverable: 16),
      ),
      conditionOn(
        ConditionTarget.overall,
        least: 70,
        status: ConditionStatus.failed,
        lines: (covered: 699, coverable: 1000),
      ),
    ],
  ).input,
).result;
