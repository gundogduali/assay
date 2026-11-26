import 'package:assay/assay.dart';
import 'package:assay_cli/assay_cli.dart';
import 'package:test/test.dart';

import '../support/console_text.dart';
import '../support/memory_project.dart';
import '../support/results.dart';
import '../support/test_rules.dart';
import '../support/violations.dart';

/// The console reporter draws one layout in three forms. Most of these
/// tests read the form for a terminal without its colour, which shows the
/// Unicode marks; the tests of the plain form and of the colour are at the
/// end.
void main() {
  const onTerminal = ConsoleReporter(style: ConsoleStyle.terminalWithoutColour);
  const plain = ConsoleReporter();

  group('the console reporter', () {
    final approved = ResultParts(
      preset: 'core',
      rulesOn: _coreRules,
      files: [
        _judged('lib/core/api/client.dart'),
        _judged('lib/cart/cart_repository.dart'),
        for (var index = 0; index < 212; index++)
          _judged('lib/other/file_$index.dart'),
      ],
      violations: [
        _violation(
          'lib/cart/cart_repository.dart',
          line: 57,
          column: 5,
          of: _of(
            'avoid_swallowed_errors',
            message: 'This catch clause discards the error it caught.',
            howToFix: 'Rethrow, log, or carry it in the value you return.',
          ),
        ),
        _violation(
          'lib/core/api/client.dart',
          line: 12,
          column: 24,
          of: _of(
            'avoid_dynamic',
            message: 'The type is dynamic.',
            howToFix: 'Name the type.',
          ),
        ),
        _violation(
          'lib/cart/cart_repository.dart',
          line: 88,
          column: 3,
          of: _of(
            'no_placeholder_implementation',
            message: 'This is a placeholder.',
            howToFix: 'Write the implementation.',
          ),
        ),
        _violation(
          'lib/cart/cart_repository.dart',
          line: 42,
          column: 18,
          of: _of(
            'avoid_non_null_assertion',
            message: "'!' throws at run time when the value is null.",
            howToFix: "Test for null, or use '??', '?.' or a pattern.",
          ),
        ),
      ],
    ).result;

    test('prints the first line, the violations under their files, each '
        'violated rule once with its message and its how-to-fix text, the '
        'verdict with the counts, and what to do next', () {
      expect(onTerminal.report(approved), '''
assay check · core · 5 rules · 214 files

lib/cart/cart_repository.dart            [3]
  ✗ 42:18  avoid_non_null_assertion
  ✗ 57:5   avoid_swallowed_errors
  ✗ 88:3   no_placeholder_implementation

lib/core/api/client.dart                 [1]
  ✗ 12:24  avoid_dynamic

Rules
  avoid_non_null_assertion       [×1 blocking]
    '!' throws at run time when the value is null.
    → Test for null, or use '??', '?.' or a pattern.
  avoid_swallowed_errors         [×1 blocking]
    This catch clause discards the error it caught.
    → Rethrow, log, or carry it in the value you return.
  no_placeholder_implementation  [×1 blocking]
    This is a placeholder.
    → Write the implementation.
  avoid_dynamic                  [×1 blocking]
    The type is dynamic.
    → Name the type.

✗ FAIL  4 blocking · 0 advisory · 2 of 214 files
  Next: fix the blocking violations, then run `assay check` again.
''');
    });

    test('prints the same layout in ASCII characters in the plain form', () {
      expect(plain.report(approved), '''
assay check * core * 5 rules * 214 files

lib/cart/cart_repository.dart            [3]
  x 42:18  avoid_non_null_assertion
  x 57:5   avoid_swallowed_errors
  x 88:3   no_placeholder_implementation

lib/core/api/client.dart                 [1]
  x 12:24  avoid_dynamic

Rules
  avoid_non_null_assertion       [x1 blocking]
    '!' throws at run time when the value is null.
    -> Test for null, or use '??', '?.' or a pattern.
  avoid_swallowed_errors         [x1 blocking]
    This catch clause discards the error it caught.
    -> Rethrow, log, or carry it in the value you return.
  no_placeholder_implementation  [x1 blocking]
    This is a placeholder.
    -> Write the implementation.
  avoid_dynamic                  [x1 blocking]
    The type is dynamic.
    -> Name the type.

x FAIL  4 blocking * 0 advisory * 2 of 214 files
  Next: fix the blocking violations, then run `assay check` again.
''');
    });
  });

  group('the first line of the console report', () {
    String firstLine(AssayResult result) =>
        onTerminal.report(result).split('\n').first;

    test('says that the preset is the development variant', () {
      expect(
        firstLine(
          ResultParts(
            preset: 'core',
            presetIsDevelopmentVariant: true,
            rulesOn: _coreRules,
            files: [_judged('lib/a.dart'), _judged('lib/b.dart')],
          ).result,
        ),
        'assay check · core (development variant) · 5 rules · 2 files',
      );
    });

    test('says that no preset is adopted', () {
      expect(
        firstLine(ResultParts(files: [_judged('lib/a.dart')]).result),
        'assay check · no preset · 0 rules · 1 file',
      );
    });

    test('counts one rule and one file in the singular', () {
      expect(
        firstLine(
          ResultParts(
            preset: 'core',
            rulesOn: ['avoid_dynamic'],
            files: [_judged('lib/a.dart')],
          ).result,
        ),
        'assay check · core · 1 rule · 1 file',
      );
    });

    test('counts the files judged, and not those that are not judged', () {
      expect(
        firstLine(
          ResultParts(
            preset: 'core',
            rulesOn: _coreRules,
            files: [_judged('lib/a.dart'), _notJudged('lib/broken.dart')],
            compileErrors: [_compileError('lib/broken.dart')],
          ).result,
        ),
        'assay check · core · 5 rules · 1 file',
      );
    });

    test('says that the files are those of the given paths', () {
      expect(
        firstLine(
          ResultParts(
            scope: ResultScope.paths,
            preset: 'core',
            rulesOn: _coreRules,
            files: [_judged('lib/a.dart'), _judged('lib/b.dart')],
          ).result,
        ),
        'assay check · core · 5 rules · 2 files in the given paths',
      );
    });

    test('is followed by the rules that are switched off', () {
      expect(
        onTerminal.report(
          ResultParts(
            preset: 'core',
            rulesOn: ['avoid_dynamic', 'avoid_swallowed_errors'],
            rulesOff: ['no_magic_number', 'avoid_late'],
            files: [_judged('lib/a.dart')],
          ).result,
        ),
        '''
assay check · core · 2 rules · 1 file
  Rules switched off: no_magic_number, avoid_late

✓ PASS  0 blocking · 0 advisory · 0 of 1 file
''',
      );
    });

    test('is followed by nothing when no rule is switched off', () {
      expect(
        onTerminal.report(const ResultParts(preset: 'core').result),
        isNot(contains('switched off')),
      );
    });

    test('breaks a long list of rules that are switched off between two '
        'names', () {
      final text = onTerminal.report(
        const ResultParts(
          preset: 'strict',
          rulesOff: [
            'avoid_non_null_assertion',
            'no_placeholder_implementation',
            'suppression_requires_justification',
            'avoid_swallowed_errors',
          ],
        ).result,
      );

      expect(text.split('\n').sublist(1, 3), [
        '  Rules switched off: avoid_non_null_assertion, '
            'no_placeholder_implementation,',
        '                      suppression_requires_justification, '
            'avoid_swallowed_errors',
      ]);
    });
  });

  group('the files with violations in the console report', () {
    test('are in the order of their paths, and judged files without a '
        'violation are left out', () {
      final text = onTerminal.report(
        ResultParts(
          files: [
            _judged('lib/b.dart'),
            _judged('lib/clean.dart'),
            _judged('lib/a.dart'),
          ],
          violations: [
            _violation(
              'lib/b.dart',
              line: 1,
              column: 1,
              of: _of('avoid_dynamic'),
            ),
            _violation(
              'lib/a.dart',
              line: 1,
              column: 1,
              of: _of('avoid_dynamic'),
            ),
          ],
        ).result,
      );

      expect(_headings(text), [
        'lib/a.dart                               [1]',
        'lib/b.dart                               [1]',
      ]);
    });

    test('list their violations in source order, whatever the tier, with '
        'one mark for a blocking violation and another for an advisory '
        'one', () {
      final result = ResultParts(
        files: [_judged('lib/a.dart')],
        violations: [
          _violation(
            'lib/a.dart',
            line: 2,
            column: 1,
            of: _of('avoid_late', tier: Tier.advisory),
          ),
          _violation(
            'lib/a.dart',
            line: 30,
            column: 5,
            of: _of('avoid_dynamic'),
          ),
          _violation(
            'lib/a.dart',
            line: 7,
            column: 9,
            of: _of('avoid_non_null_assertion'),
          ),
          _violation(
            'lib/a.dart',
            line: 7,
            column: 3,
            of: _of('avoid_dynamic'),
          ),
        ],
      ).result;

      expect(_rowsOf(onTerminal.report(result)), [
        '  ! 2:1   avoid_late',
        '  ✗ 7:3   avoid_dynamic',
        '  ✗ 7:9   avoid_non_null_assertion',
        '  ✗ 30:5  avoid_dynamic',
      ]);
      expect(_rowsOf(plain.report(result)), [
        '  ! 2:1   avoid_late',
        '  x 7:3   avoid_dynamic',
        '  x 7:9   avoid_non_null_assertion',
        '  x 30:5  avoid_dynamic',
      ]);
    });

    test('keep the whole of a long path, which pushes its chip to the '
        'right', () {
      const long =
          'lib/features/checkout/presentation/widgets/order_summary_card.dart';
      final text = onTerminal.report(
        ResultParts(
          files: [_judged(long), _judged('lib/a.dart')],
          violations: [
            _violation(long, line: 1, column: 1, of: _of('avoid_dynamic')),
            _violation(
              'lib/a.dart',
              line: 1,
              column: 1,
              of: _of('avoid_dynamic'),
            ),
          ],
        ).result,
      );

      expect(_headings(text), [
        'lib/a.dart                               [1]',
        '$long  [1]',
      ]);
    });
  });

  group('the rules in the console report', () {
    test('are each printed once, in the order in which the report first '
        'names them, with the number of their violations and their '
        'tier', () {
      final text = onTerminal.report(
        ResultParts(
          files: [_judged('lib/a.dart'), _judged('lib/b.dart')],
          violations: [
            _violation(
              'lib/b.dart',
              line: 1,
              column: 1,
              of: _of('avoid_dynamic'),
            ),
            _violation(
              'lib/b.dart',
              line: 2,
              column: 1,
              of: _of('avoid_late', tier: Tier.advisory),
            ),
            _violation(
              'lib/a.dart',
              line: 9,
              column: 1,
              of: _of('avoid_dynamic'),
            ),
            _violation(
              'lib/a.dart',
              line: 3,
              column: 1,
              of: _of('avoid_late', tier: Tier.advisory),
            ),
            _violation(
              'lib/a.dart',
              line: 5,
              column: 1,
              of: _of('avoid_dynamic'),
            ),
          ],
        ).result,
      );

      expect(text, '''
assay check · no preset · 0 rules · 2 files

lib/a.dart                               [3]
  ! 3:1  avoid_late
  ✗ 5:1  avoid_dynamic
  ✗ 9:1  avoid_dynamic

lib/b.dart                               [2]
  ✗ 1:1  avoid_dynamic
  ! 2:1  avoid_late

Rules
  avoid_late     [×2 advisory]
    A message.
    → A way to fix it.
  avoid_dynamic  [×3 blocking]
    A message.
    → A way to fix it.

✗ FAIL  3 blocking · 2 advisory · 2 of 2 files
  Next: fix the blocking violations, then run `assay check` again.
''');
    });

    test('break a long message and a long how-to-fix text between words, '
        'at 80 columns', () {
      final text = onTerminal.report(
        ResultParts(
          files: [_judged('lib/a.dart')],
          violations: [
            _violation(
              'lib/a.dart',
              line: 8,
              column: 24,
              of: _of(
                'suppression_requires_justification',
                message:
                    'This suppression has no justification: the line directly '
                    'above it is not a plain comment that says why it is '
                    'needed.',
                howToFix:
                    'Fix what the suppression hides and delete it, or write '
                    "the reason in a '//' comment on the line directly above "
                    'the suppression (above the code line, when the '
                    'suppression ends one); each suppression needs its own.',
              ),
            ),
          ],
        ).result,
      );

      expect(
        text,
        contains('''
Rules
  suppression_requires_justification  [×1 blocking]
    This suppression has no justification: the line directly above it is not a
    plain comment that says why it is needed.
    → Fix what the suppression hides and delete it, or write the reason in a
      '//' comment on the line directly above the suppression (above the code
      line, when the suppression ends one); each suppression needs its own.
'''),
      );
      expect(widestLine(text), lessThanOrEqualTo(80));
    });

    test('leave the message to the violations where those of one rule '
        'differ in it, and keep the how-to-fix text they share', () {
      final text = onTerminal.report(
        ResultParts(
          files: [_judged('lib/a.dart')],
          violations: [
            _violation(
              'lib/a.dart',
              line: 4,
              column: 1,
              of: _of(
                'max_function_length',
                tier: Tier.advisory,
                message: 'The function has 80 lines; the limit is 60.',
                howToFix: 'Split the function.',
              ),
            ),
            _violation(
              'lib/a.dart',
              line: 120,
              column: 3,
              of: _of(
                'max_function_length',
                tier: Tier.advisory,
                message: 'The function has 61 lines; the limit is 60.',
                howToFix: 'Split the function.',
              ),
            ),
            _violation(
              'lib/a.dart',
              line: 9,
              column: 1,
              of: _of('avoid_dynamic'),
            ),
          ],
        ).result,
      );

      expect(text, '''
assay check · no preset · 0 rules · 1 file

lib/a.dart                               [3]
  ! 4:1    max_function_length
           The function has 80 lines; the limit is 60.
  ✗ 9:1    avoid_dynamic
  ! 120:3  max_function_length
           The function has 61 lines; the limit is 60.

Rules
  max_function_length  [×2 advisory]
    → Split the function.
  avoid_dynamic        [×1 blocking]
    A message.
    → A way to fix it.

✗ FAIL  1 blocking · 2 advisory · 1 of 1 file
  Next: fix the blocking violations, then run `assay check` again.
''');
    });

    test('leave the how-to-fix text to the violations as well where they '
        'differ in it', () {
      final text = plain.report(
        ResultParts(
          files: [_judged('lib/a.dart')],
          violations: [
            _violation(
              'lib/a.dart',
              line: 4,
              column: 1,
              of: _of('a_rule', message: 'One message.', howToFix: 'One way.'),
            ),
            _violation(
              'lib/a.dart',
              line: 5,
              column: 1,
              of: _of(
                'a_rule',
                message: 'Another message.',
                howToFix: 'Another way.',
              ),
            ),
          ],
        ).result,
      );

      expect(
        text,
        contains('''
lib/a.dart                               [2]
  x 4:1  a_rule
         One message.
         -> One way.
  x 5:1  a_rule
         Another message.
         -> Another way.

Rules
  a_rule  [x2 blocking]

x FAIL'''),
      );
    });
    test('print no line for a how-to-fix text that is empty, as it is for a '
        'violation from the standard analysis command that came without a '
        'correction', () {
      final text = plain.report(
        ResultParts(
          files: [_judged('lib/a.dart')],
          violations: [
            _violation(
              'lib/a.dart',
              line: 4,
              column: 1,
              of: _of('an_sdk_lint', message: 'One message.', howToFix: ''),
            ),
            _violation(
              'lib/a.dart',
              line: 5,
              column: 1,
              of: _of(
                'another_sdk_lint',
                message: 'A second message.',
                howToFix: '',
              ),
            ),
            _violation(
              'lib/a.dart',
              line: 6,
              column: 1,
              of: _of(
                'another_sdk_lint',
                message: 'A third message.',
                howToFix: '',
              ),
            ),
          ],
        ).result,
      );

      expect(
        text,
        contains('''
lib/a.dart                               [3]
  x 4:1  an_sdk_lint
  x 5:1  another_sdk_lint
         A second message.
  x 6:1  another_sdk_lint
         A third message.

Rules
  an_sdk_lint       [x1 blocking]
    One message.
  another_sdk_lint  [x2 blocking]

x FAIL'''),
      );
      expect(text, isNot(contains('->')));
    });
  });

  group('a file that is not judged, in the console report,', () {
    final broken = ResultParts(
      preset: 'core',
      rulesOn: _coreRules,
      files: [
        _judged('lib/b.dart'),
        _notJudged('lib/z_broken.dart'),
        _judged('lib/a.dart'),
        _notJudged('lib/m_broken.dart'),
      ],
      compileErrors: [
        _compileError('lib/z_broken.dart'),
        CompileError(
          file: 'lib/m_broken.dart',
          range: rangeAt(12, 3, 4),
          code: 'undefined_identifier',
          message: "Undefined name 'missingValue'.",
        ),
        CompileError(
          file: 'lib/m_broken.dart',
          range: rangeAt(3, 15, 16),
          code: 'invalid_assignment',
          message:
              "A value of type 'String' can't be assigned to a variable of "
              "type 'int'.",
        ),
      ],
      violations: [
        _violation('lib/b.dart', line: 1, column: 1, of: _of('avoid_dynamic')),
      ],
    ).result;

    test('is marked as not judged and lists its compile errors in source '
        "order, each with the analyzer's code and message, before the "
        'files with violations', () {
      expect(onTerminal.report(broken), '''
assay check · core · 5 rules · 2 files

lib/m_broken.dart                        [not judged · 2 compile errors]
  ✗ 3:15  invalid_assignment
          A value of type 'String' can't be assigned to a variable of type
          'int'.
  ✗ 12:3  undefined_identifier
          Undefined name 'missingValue'.

lib/z_broken.dart                        [not judged · 1 compile error]
  ✗ 1:1  a_code
         An error.

lib/b.dart                               [1]
  ✗ 1:1  avoid_dynamic

Rules
  avoid_dynamic  [×1 blocking]
    A message.
    → A way to fix it.

✗ FAIL  1 blocking · 0 advisory · 1 of 2 files · 2 not judged
  Next: fix the compile errors and the blocking violations, then run
        `assay check` again.
''');
    });

    test('makes the judgement fail by itself, and the next step is to fix '
        'the compile errors', () {
      final text = plain.report(
        ResultParts(
          preset: 'core',
          rulesOn: _coreRules,
          files: [_notJudged('lib/broken.dart')],
          compileErrors: [_compileError('lib/broken.dart')],
        ).result,
      );

      expect(text, '''
assay check * core * 5 rules * 0 files

lib/broken.dart                          [not judged * 1 compile error]
  x 1:1  a_code
         An error.

x FAIL  0 blocking * 0 advisory * 0 of 0 files * 1 not judged
  Next: fix the compile errors, then run `assay check` again.
''');
    });
  });

  group('configuration errors, in the console report,', () {
    final misconfigured = const ResultParts(
      preset: 'core',
      presetIsDevelopmentVariant: true,
      rulesOn: _coreRules,
      configurationErrors: [
        ResultConfigurationError(
          file: 'analysis_options.yaml',
          key: 'assay.rules.avoid_dynamic.max',
          message: 'The rule `avoid_dynamic` has no rule parameter `max`.',
        ),
        ResultConfigurationError(
          file: 'options/shared.yaml',
          key: null,
          message: 'The options file is not a map.',
        ),
      ],
    ).result;

    test('are each printed with their file and their key, and the verdict '
        'says that nothing was judged', () {
      expect(onTerminal.report(misconfigured), '''
assay check · core (development variant) · 5 rules · 0 files

Configuration errors  [2]
  ✗ analysis_options.yaml: assay.rules.avoid_dynamic.max
    The rule `avoid_dynamic` has no rule parameter `max`.
  ✗ options/shared.yaml
    The options file is not a map.

✗ FAIL  2 configuration errors · nothing was judged
  Next: correct the configuration errors, then run `assay check` again.
''');
    });

    test('are printed in ASCII characters in the plain form', () {
      expect(plain.report(misconfigured), '''
assay check * core (development variant) * 5 rules * 0 files

Configuration errors  [2]
  x analysis_options.yaml: assay.rules.avoid_dynamic.max
    The rule `avoid_dynamic` has no rule parameter `max`.
  x options/shared.yaml
    The options file is not a map.

x FAIL  2 configuration errors * nothing was judged
  Next: correct the configuration errors, then run `assay check` again.
''');
    });

    test('are counted in the singular when there is one, and their long '
        'messages are broken between words', () {
      final text = onTerminal.report(
        const ResultParts(
          scope: ResultScope.paths,
          configurationErrors: [
            ResultConfigurationError(
              file: 'analysis_options.yaml',
              key: 'assay.excluded',
              message:
                  'The `assay:` key has no key `excluded`. Its keys are '
                  '`exclude`, `rules` and `cross_file`.',
            ),
          ],
        ).result,
      );

      expect(text, '''
assay check · no preset · 0 rules · 0 files in the given paths

Configuration errors  [1]
  ✗ analysis_options.yaml: assay.excluded
    The `assay:` key has no key `excluded`. Its keys are `exclude`, `rules` and
    `cross_file`.

✗ FAIL  1 configuration error · nothing was judged
  Next: correct the configuration errors, then run `assay check` again.
''');
    });
  });

  group('the console report of a judgement that passes', () {
    test('is the first line and the verdict, with no empty block and no '
        'next step', () {
      final result = ResultParts(
        preset: 'core',
        rulesOn: _coreRules,
        files: [_judged('lib/clean.dart'), _judged('lib/other.dart')],
      ).result;

      expect(onTerminal.report(result), '''
assay check · core · 5 rules · 2 files

✓ PASS  0 blocking · 0 advisory · 0 of 2 files
''');
      expect(plain.report(result), '''
assay check * core * 5 rules * 2 files

ok PASS  0 blocking * 0 advisory * 0 of 2 files
''');
    });

    test('still lists advisory violations, which do not make it fail', () {
      final text = onTerminal.report(
        ResultParts(
          preset: 'recommended',
          rulesOn: ['avoid_late'],
          files: [_judged('lib/a.dart'), _judged('lib/b.dart')],
          violations: [
            _violation(
              'lib/a.dart',
              line: 1,
              column: 1,
              of: _of('avoid_late', tier: Tier.advisory),
            ),
          ],
        ).result,
      );

      expect(text, '''
assay check · recommended · 1 rule · 2 files

lib/a.dart                               [1]
  ! 1:1  avoid_late

Rules
  avoid_late  [×1 advisory]
    A message.
    → A way to fix it.

✓ PASS  0 blocking · 1 advisory · 1 of 2 files
''');
    });
  });

  group('the console report of what the engine found with a blocking rule '
      'and an advisory test rule,', () {
    final rules = RuleRegistry(const [
      AvoidNonNullAssertion(),
      ReportNamedFunctions(),
    ]);

    Future<AssayResult> judge(String source) async {
      final project = memoryProject({
        'analysis_options.yaml': adoptsPreset,
        'lib/source.dart': source,
      }, rulesOn: rules.rules.map((rule) => rule.name));
      try {
        return await Engine(
          rules: rules,
        ).judge(project, project.readConfiguration(rules));
      } finally {
        await project.dispose();
      }
    }

    test('marks the advisory violation and the blocking one differently, '
        'names the tier of each rule, and fails on the blocking one', () async {
      final result = await judge('''
void target() {}

int lengthOf(String? text) => text!.length;
''');

      expect(onTerminal.report(result), '''
assay check · core · 2 rules · 1 file

lib/source.dart                          [2]
  ! 1:1   report_named_functions
  ✗ 3:35  avoid_non_null_assertion

Rules
  report_named_functions    [×1 advisory]
    A function has a reported name.
    → Rename the function.
  avoid_non_null_assertion  [×1 blocking]
    The '!' operator throws at run time when the value is null.
    → Handle the null case: test for null, or use '??', '?.' or a null-check
      pattern.

✗ FAIL  1 blocking · 1 advisory · 1 of 1 file
  Next: fix the blocking violations, then run `assay check` again.
''');
    });

    test('passes on the advisory violation alone, in the plain form '
        'too', () async {
      final result = await judge('void target() {}\n');

      expect(plain.report(result), '''
assay check * core * 2 rules * 1 file

lib/source.dart                          [1]
  ! 1:1  report_named_functions

Rules
  report_named_functions  [x1 advisory]
    A function has a reported name.
    -> Rename the function.

ok PASS  0 blocking * 1 advisory * 1 of 1 file
''');
    });
  });

  group('the verdict line of the console reporter', () {
    test('is the last block of a report without its next step', () {
      final result = ResultParts(
        files: [_judged('lib/a.dart'), _judged('lib/b.dart')],
        violations: [
          _violation(
            'lib/a.dart',
            line: 1,
            column: 1,
            of: _of('avoid_dynamic'),
          ),
        ],
      ).result;

      expect(
        plain.verdict(result),
        'x FAIL  1 blocking * 0 advisory * 1 of 2 files',
      );
      expect(
        onTerminal.verdict(result),
        '✗ FAIL  1 blocking · 0 advisory · 1 of 2 files',
      );
    });
  });

  group('the forms of the console report', () {
    final everything = resultWithEverything();

    test('the plain form holds ASCII characters only and no escape '
        'code', () {
      final text = plain.report(everything);

      expect(text, isNot(contains('\x1B')));
      expect(nonAsciiIn(text), isEmpty);
    });

    test('the plain form is what a reporter writes unless it is given a '
        'style', () {
      expect(const ConsoleReporter().style, ConsoleStyle.plain);
    });

    test('the form for a terminal without colour holds no escape code', () {
      expect(onTerminal.report(everything), isNot(contains('\x1B')));
    });

    test('the form for a terminal colours a failing verdict red, a passing '
        'one green, the mark of a blocking violation red and the mark of '
        'an advisory one yellow, and dims what is secondary', () {
      const coloured = ConsoleReporter(style: ConsoleStyle.terminal);
      final failing = coloured.report(everything);
      final passing = coloured.report(
        ResultParts(preset: 'core', files: [_judged('lib/a.dart')]).result,
      );

      expect(failing, contains('\x1B[31m✗ FAIL\x1B[0m'));
      expect(passing, contains('\x1B[32m✓ PASS\x1B[0m'));
      expect(failing, contains('  \x1B[31m✗\x1B[0m 12:9  avoid_dynamic'));
      expect(failing, contains('  \x1B[33m!\x1B[0m 1:1   max_file_length'));
      expect(failing, contains('\x1B[2m[×1 blocking]\x1B[0m'));
      expect(failing, contains('    \x1B[2m→ Name the type.\x1B[0m'));
      expect(
        failing,
        contains('\x1B[31m[not judged · 1 compile error]\x1B[0m'),
      );
      expect(
        failing,
        startsWith('\x1B[1massay check\x1B[0m\x1B[2m · core · 0 rules · '),
      );
    });

    test('the colour changes nothing but the colour', () {
      const coloured = ConsoleReporter(style: ConsoleStyle.terminal);

      expect(
        withoutColour(coloured.report(everything)),
        onTerminal.report(everything),
      );
    });

    test('a result that has everything a result can hold is printed '
        'whole', () {
      expect(onTerminal.report(everything), '''
assay check · core · 0 rules · 1 file in the given paths
  Rules switched off: avoid_late

Configuration errors  [2]
  ✗ analysis_options.yaml: assay.rules.avoid_dynamic.max
    The rule `avoid_dynamic` has no rule parameter named `max`.
  ✗ options/shared.yaml
    The options file is not a map.

lib/broken.dart                          [not judged · 1 compile error]
  ✗ 3:15  invalid_assignment
          A value of type 'String' can't be assigned.

lib/a.dart                               [2]
  ! 1:1   max_file_length
  ✗ 12:9  avoid_dynamic

Rules
  max_file_length  [×1 advisory]
    The file is too long.
    → Split the file.
  avoid_dynamic    [×1 blocking]
    The type is dynamic.
    → Name the type.

✗ FAIL  2 configuration errors · nothing was judged
  Next: correct the configuration errors, then run `assay check` again.
''');
    });
  });

  group('the console report of the project-file checks', () {
    test('names the checks that ran and those switched off in the first '
        'lines, lists the results by file, the checks that failed and the '
        'files not checked, and closes with what the checks read', () {
      expect(plain.report(projectFilesResult()), '''
assay project-files * strict * 2 checks * 3 files
  Checks switched off: app_backup_allowed

android/app/src/main/AndroidManifest.xml  [1]
  ! 3:14  debuggable_app

assets/.env                              [1]
  ! 2:1  secret_in_shipped_file

assets/release.jks                       [1]
  ! 1:1  secret_in_shipped_file

Checks
  debuggable_app          [x1 advisory]
    The release build of the app can be debugged.
    -> Take android:debuggable out of the manifest.
  secret_in_shipped_file  [x2 advisory]
    This is a secret bound to `API_SECRET`, in a file the app ships.
    -> Keep it out of the app.

Checks that failed  [1]
  x cleartext_traffic_allowed
    The check failed with `Bad state: broke`. That is a defect of the check, not
    of the project.

Not checked  [1]
  `ios/Runner/Info.plist` is a binary property list, so no check judged it.

ok PASS  0 blocking * 3 advisory * 3 of 3 files
The project-file checks read 4 files and took 1.3 s.
''');
    });
  });

  group('the style of standard output', () {
    ConsoleStyle styleOf(
      ColourChoice choice, {
      bool outIsTerminal = false,
      bool noColour = false,
    }) => ConsoleStyle.of(
      choice,
      outIsTerminal: outIsTerminal,
      noColour: noColour,
    );

    test('is the plain form when standard output is not a terminal', () {
      expect(styleOf(ColourChoice.auto), ConsoleStyle.plain);
      expect(styleOf(ColourChoice.auto, noColour: true), ConsoleStyle.plain);
    });

    test('is the form for a terminal when standard output is one', () {
      expect(
        styleOf(ColourChoice.auto, outIsTerminal: true),
        ConsoleStyle.terminal,
      );
    });

    test('keeps the Unicode marks and drops the colour on a terminal when '
        'NO_COLOR is set', () {
      expect(
        styleOf(ColourChoice.auto, outIsTerminal: true, noColour: true),
        ConsoleStyle.terminalWithoutColour,
      );
    });

    test('is forced by the two other choices, whatever standard output '
        'is', () {
      for (final outIsTerminal in [true, false]) {
        for (final noColour in [true, false]) {
          expect(
            styleOf(
              ColourChoice.always,
              outIsTerminal: outIsTerminal,
              noColour: noColour,
            ),
            ConsoleStyle.terminal,
          );
          expect(
            styleOf(
              ColourChoice.never,
              outIsTerminal: outIsTerminal,
              noColour: noColour,
            ),
            ConsoleStyle.plain,
          );
        }
      }
    });
  });
}

const _coreRules = [
  'avoid_dynamic',
  'avoid_non_null_assertion',
  'avoid_swallowed_errors',
  'no_placeholder_implementation',
  'suppression_requires_justification',
];

/// The lines of [text] that head the block of a file.
List<String> _headings(String text) => [
  for (final line in text.split('\n'))
    if (line.startsWith('lib/')) line,
];

/// The lines of [text] that are the row of a violation.
List<String> _rowsOf(String text) => [
  for (final line in text.split('\n'))
    if (RegExp(r'^  \S \d+:\d+ ').hasMatch(line)) line,
];

ResultFile _judged(String path) =>
    ResultFile(path: path, status: FileStatus.judged);

ResultFile _notJudged(String path) =>
    ResultFile(path: path, status: FileStatus.notJudged);

CompileError _compileError(String file) => CompileError(
  file: file,
  range: rangeAt(1, 1, 2),
  code: 'a_code',
  message: 'An error.',
);

/// What a violation of [rule] reports in these tests: a message and a way
/// to fix it that say nothing, unless given.
Reported _of(
  String rule, {
  Tier tier = Tier.blocking,
  String message = 'A message.',
  String howToFix = 'A way to fix it.',
}) => Reported(rule: rule, tier: tier, message: message, howToFix: howToFix);

ResultViolation _violation(
  String file, {
  required int line,
  required int column,
  required Reported of,
}) => ResultViolation(
  rule: of.rule,
  source: ViolationSource.assay,
  tier: of.tier,
  file: file,
  range: rangeAt(line, column, column + 1),
  message: of.message,
  howToFix: of.howToFix,
  fingerprint: Fingerprint(
    rule: of.rule,
    file: file,
    lineDigest: '',
    ordinal: 0,
  ),
);
