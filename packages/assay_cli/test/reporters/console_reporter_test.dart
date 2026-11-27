import 'package:assay/assay.dart';
import 'package:assay_cli/assay_cli.dart';
import 'package:test/test.dart';

import '../support/console_text.dart';
import '../support/memory_project.dart';
import '../support/results.dart';
import '../support/test_rules.dart';
import '../support/violations.dart';

/// The console reporter draws one layout in three forms, in boxes as wide
/// as its page. Most of these tests read the form for a terminal without
/// its colour, which shows the Unicode marks, at the width of a page that
/// is no terminal; the tests of the plain form, of the colour and of other
/// widths are at the end.
void main() {
  const onTerminal = ConsoleReporter(style: ConsoleStyle.terminalWithoutColour);
  const plain = ConsoleReporter();

  /// The rows of the box titled [title] in the report of [result] for a
  /// terminal without colour.
  List<String> rowsIn(AssayResult result, String title) =>
      rowsOfBox(onTerminal.report(result), title);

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

    test('draws the head, the violations under their files, each violated '
        'rule once with its message and its how-to-fix text, and the verdict '
        'with the counts and what to do next, each in a box', () {
      expect(onTerminal.report(approved), '''
╭─ assay check ────────────────────────────────────────────────────────────────────────────────────╮
│ Preset  core                                                                                     │
│ Rules   5                                                                                        │
│ Files   214                                                                                      │
╰──────────────────────────────────────────────────────────────────────────────────────────────────╯

╭─ Violations ────────────────────────────────────────────────────────────────────── 4 in 2 files ─╮
│    Line   Rule                           Tier                                                    │
│    ──────────────────────────────────────────────                                                │
│ lib/cart/cart_repository.dart  3 violations                                                      │
│ ✗  42:18  avoid_non_null_assertion       blocking                                                │
│ ✗  57:5   avoid_swallowed_errors         blocking                                                │
│ ✗  88:3   no_placeholder_implementation  blocking                                                │
│                                                                                                  │
│ lib/core/api/client.dart  1 violation                                                            │
│ ✗  12:24  avoid_dynamic                  blocking                                                │
╰──────────────────────────────────────────────────────────────────────────────────────────────────╯

╭─ Rules ──────────────────────────────────────────────────────────────────────────────────────────╮
│ Rule                           Tier      Count                                                   │
│ ──────────────────────────────────────────────                                                   │
│ avoid_non_null_assertion       blocking      1                                                   │
│   '!' throws at run time when the value is null.                                                 │
│   → Test for null, or use '??', '?.' or a pattern.                                               │
│                                                                                                  │
│ avoid_swallowed_errors         blocking      1                                                   │
│   This catch clause discards the error it caught.                                                │
│   → Rethrow, log, or carry it in the value you return.                                           │
│                                                                                                  │
│ no_placeholder_implementation  blocking      1                                                   │
│   This is a placeholder.                                                                         │
│   → Write the implementation.                                                                    │
│                                                                                                  │
│ avoid_dynamic                  blocking      1                                                   │
│   The type is dynamic.                                                                           │
│   → Name the type.                                                                               │
╰──────────────────────────────────────────────────────────────────────────────────────────────────╯

╭─ ✗ FAIL ─────────────────────────────────────────────────────────────────────────────────────────╮
│ 4 blocking · 0 advisory · 2 of 214 files                                                         │
│ → Next: fix the blocking violations, then run `assay check` again.                               │
╰──────────────────────────────────────────────────────────────────────────────────────────────────╯
''');
    });

    test('draws the same boxes in ASCII characters in the plain form', () {
      expect(plain.report(approved), '''
+- assay check ------------------------------------------------------------------------------------+
| Preset  core                                                                                     |
| Rules   5                                                                                        |
| Files   214                                                                                      |
+--------------------------------------------------------------------------------------------------+

+- Violations ---------------------------------------------------------------------- 4 in 2 files -+
|    Line   Rule                           Tier                                                    |
|    ----------------------------------------------                                                |
| lib/cart/cart_repository.dart  3 violations                                                      |
| x  42:18  avoid_non_null_assertion       blocking                                                |
| x  57:5   avoid_swallowed_errors         blocking                                                |
| x  88:3   no_placeholder_implementation  blocking                                                |
|                                                                                                  |
| lib/core/api/client.dart  1 violation                                                            |
| x  12:24  avoid_dynamic                  blocking                                                |
+--------------------------------------------------------------------------------------------------+

+- Rules ------------------------------------------------------------------------------------------+
| Rule                           Tier      Count                                                   |
| ----------------------------------------------                                                   |
| avoid_non_null_assertion       blocking      1                                                   |
|   '!' throws at run time when the value is null.                                                 |
|   -> Test for null, or use '??', '?.' or a pattern.                                              |
|                                                                                                  |
| avoid_swallowed_errors         blocking      1                                                   |
|   This catch clause discards the error it caught.                                                |
|   -> Rethrow, log, or carry it in the value you return.                                          |
|                                                                                                  |
| no_placeholder_implementation  blocking      1                                                   |
|   This is a placeholder.                                                                         |
|   -> Write the implementation.                                                                   |
|                                                                                                  |
| avoid_dynamic                  blocking      1                                                   |
|   The type is dynamic.                                                                           |
|   -> Name the type.                                                                              |
+--------------------------------------------------------------------------------------------------+

+- x FAIL -----------------------------------------------------------------------------------------+
| 4 blocking * 0 advisory * 2 of 214 files                                                         |
| -> Next: fix the blocking violations, then run `assay check` again.                              |
+--------------------------------------------------------------------------------------------------+
''');
    });
  });

  group('the head of the console report', () {
    test('says that the preset is the development variant', () {
      expect(
        rowsIn(
          ResultParts(
            preset: 'core',
            presetIsDevelopmentVariant: true,
            rulesOn: _coreRules,
            files: [_judged('lib/a.dart'), _judged('lib/b.dart')],
          ).result,
          'assay check',
        ),
        ['Preset  core (development variant)', 'Rules   5', 'Files   2'],
      );
    });

    test('says that no preset is adopted', () {
      expect(
        rowsIn(
          ResultParts(files: [_judged('lib/a.dart')]).result,
          'assay check',
        ),
        ['Preset  none', 'Rules   0', 'Files   1'],
      );
    });

    test('counts the rules that are on and the files judged, and not those '
        'that are not judged', () {
      expect(
        rowsIn(
          ResultParts(
            preset: 'core',
            rulesOn: ['avoid_dynamic'],
            files: [_judged('lib/a.dart'), _notJudged('lib/broken.dart')],
            compileErrors: [_compileError('lib/broken.dart')],
          ).result,
          'assay check',
        ),
        ['Preset  core', 'Rules   1', 'Files   1'],
      );
    });

    test('says that the files are those of the given paths', () {
      expect(
        rowsIn(
          ResultParts(
            scope: ResultScope.paths,
            preset: 'core',
            rulesOn: _coreRules,
            files: [_judged('lib/a.dart'), _judged('lib/b.dart')],
          ).result,
          'assay check',
        ),
        contains('Files   2 in the given paths'),
      );
    });

    test('names the rules that are switched off', () {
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
╭─ assay check ────────────────────────────────────────────────────────────────────────────────────╮
│ Preset        core                                                                               │
│ Rules         2                                                                                  │
│ Files         1                                                                                  │
│ Switched off  no_magic_number, avoid_late                                                        │
╰──────────────────────────────────────────────────────────────────────────────────────────────────╯

╭─ ✓ PASS ─────────────────────────────────────────────────────────────────────────────────────────╮
│ 0 blocking · 0 advisory · 0 of 1 file                                                            │
╰──────────────────────────────────────────────────────────────────────────────────────────────────╯
''',
      );
    });

    test('has no such row when no rule is switched off', () {
      expect(
        onTerminal.report(const ResultParts(preset: 'core').result),
        isNot(contains('Switched off')),
      );
    });

    test('breaks a long list of rules that are switched off between two '
        'names, inside its column', () {
      final rows = rowsOfBox(
        const ConsoleReporter(
          style: ConsoleStyle.terminalWithoutColour,
          width: 60,
        ).report(
          const ResultParts(
            preset: 'strict',
            rulesOff: [
              'avoid_non_null_assertion',
              'no_placeholder_implementation',
              'suppression_requires_justification',
              'avoid_swallowed_errors',
            ],
          ).result,
        ),
        'assay check',
      );

      expect(rows.sublist(3), [
        'Switched off  avoid_non_null_assertion,',
        '              no_placeholder_implementation,',
        '              suppression_requires_justification,',
        '              avoid_swallowed_errors',
      ]);
    });
  });

  group('the violations in the console report', () {
    test('are under their files, in the order of their paths, each file '
        'with how many it has, and judged files without a violation are '
        'left out', () {
      final rows = rowsIn(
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
        'Violations',
      );

      expect(rows, [
        '   Line  Rule           Tier',
        '   ─────────────────────────────',
        'lib/a.dart  1 violation',
        '✗  1:1   avoid_dynamic  blocking',
        '',
        'lib/b.dart  1 violation',
        '✗  1:1   avoid_dynamic  blocking',
      ]);
      expect(
        boxesIn(
          onTerminal.report(
            ResultParts(
              files: [_judged('lib/a.dart'), _judged('lib/b.dart')],
              violations: [
                _violation(
                  'lib/a.dart',
                  line: 1,
                  column: 1,
                  of: _of('avoid_dynamic'),
                ),
              ],
            ).result,
          ),
        ).firstWhere((box) => box.title == 'Violations').right,
        '1 in 1 file',
      );
    });

    test('are in source order, whatever the tier, with one mark and colour '
        'for a blocking violation and another for an advisory one', () {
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

      expect(rowsIn(result, 'Violations').skip(3), [
        '!  2:1   avoid_late                advisory',
        '✗  7:3   avoid_dynamic             blocking',
        '✗  7:9   avoid_non_null_assertion  blocking',
        '✗  30:5  avoid_dynamic             blocking',
      ]);
      expect(rowsOfBox(plain.report(result), 'Violations').skip(3), [
        '!  2:1   avoid_late                advisory',
        'x  7:3   avoid_dynamic             blocking',
        'x  7:9   avoid_non_null_assertion  blocking',
        'x  30:5  avoid_dynamic             blocking',
      ]);
    });

    test('keep the whole of a long path, broken after a slash where it is '
        'wider than its box', () {
      const long =
          'lib/features/checkout/presentation/widgets/summary/order_summary_'
          'card.dart';
      final text =
          const ConsoleReporter(
            style: ConsoleStyle.terminalWithoutColour,
            width: 60,
          ).report(
            ResultParts(
              files: [_judged(long)],
              violations: [
                _violation(long, line: 1, column: 1, of: _of('avoid_dynamic')),
              ],
            ).result,
          );

      expect(rowsOfBox(text, 'Violations').sublist(2, 4), [
        'lib/features/checkout/presentation/widgets/summary/',
        'order_summary_card.dart  1 violation',
      ]);
    });
  });

  group('the rules in the console report', () {
    test('are each printed once, in the order in which the report first '
        'names them, with their tier and the number of their '
        'violations', () {
      final result = ResultParts(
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
      ).result;

      expect(rowsIn(result, 'Rules'), [
        'Rule           Tier      Count',
        '──────────────────────────────',
        'avoid_late     advisory      2',
        '  A message.',
        '  → A way to fix it.',
        '',
        'avoid_dynamic  blocking      3',
        '  A message.',
        '  → A way to fix it.',
      ]);
      expect(rowsIn(result, '✗ FAIL'), [
        '3 blocking · 2 advisory · 2 of 2 files',
        '→ Next: fix the blocking violations, then run `assay check` again.',
      ]);
    });

    test('break a long message and a long how-to-fix text between words, '
        'inside the box', () {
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

      expect(rowsOfBox(text, 'Rules').skip(3), [
        '  This suppression has no justification: the line directly above it '
            'is not a plain comment that',
        '  says why it is needed.',
        '  → Fix what the suppression hides and delete it, or write the reason '
            "in a '//' comment on the",
        '    line directly above the suppression (above the code line, when '
            'the suppression ends one);',
        '    each suppression needs its own.',
      ]);
      expect(_widths(text), everyElement(100));
    });

    test('leave the message to the violations where those of one rule '
        'differ in it, below the row of each, and keep the how-to-fix text '
        'they share', () {
      final result = ResultParts(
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
      ).result;

      expect(rowsIn(result, 'Violations').skip(3), [
        '!  4:1    max_function_length  advisory',
        '          The function has 80 lines; the limit is 60.',
        '✗  9:1    avoid_dynamic        blocking',
        '!  120:3  max_function_length  advisory',
        '          The function has 61 lines; the limit is 60.',
      ]);
      expect(rowsIn(result, 'Rules').skip(2), [
        'max_function_length  advisory      2',
        '  → Split the function.',
        '',
        'avoid_dynamic        blocking      1',
        '  A message.',
        '  → A way to fix it.',
      ]);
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

      expect(rowsOfBox(text, 'Violations').skip(3), [
        'x  4:1   a_rule  blocking',
        '         One message.',
        '         -> One way.',
        'x  5:1   a_rule  blocking',
        '         Another message.',
        '         -> Another way.',
      ]);
      expect(rowsOfBox(text, 'Rules').skip(2), ['a_rule  blocking      2']);
    });

    test('print no row for a how-to-fix text that is empty, as it is for a '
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

      expect(rowsOfBox(text, 'Violations').skip(3), [
        'x  4:1   an_sdk_lint       blocking',
        'x  5:1   another_sdk_lint  blocking',
        '         A second message.',
        'x  6:1   another_sdk_lint  blocking',
        '         A third message.',
      ]);
      expect(rowsOfBox(text, 'Rules').skip(2), [
        'an_sdk_lint       blocking      1',
        '  One message.',
        '',
        'another_sdk_lint  blocking      2',
      ]);
      expect([
        ...rowsOfBox(text, 'Violations'),
        ...rowsOfBox(text, 'Rules'),
      ], everyElement(isNot(contains('->'))));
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
        "order, each with the analyzer's code and message, in a box before "
        'the violations', () {
      final text = onTerminal.report(broken);

      expect(titlesIn(text), [
        'assay check',
        'Not judged',
        'Violations',
        'Rules',
        '✗ FAIL',
      ]);
      expect(rowsOfBox(text, 'Not judged'), [
        '   Line  Code',
        '   ──────────────────────────',
        'lib/m_broken.dart  not judged · 2 compile errors',
        '✗  3:15  invalid_assignment',
        "         A value of type 'String' can't be assigned to a variable of "
            "type 'int'.",
        '✗  12:3  undefined_identifier',
        "         Undefined name 'missingValue'.",
        '',
        'lib/z_broken.dart  not judged · 1 compile error',
        '✗  1:1   a_code',
        '         An error.',
      ]);
      expect(rowsOfBox(text, '✗ FAIL'), [
        '1 blocking · 0 advisory · 1 of 2 files · 2 not judged',
        '→ Next: fix the compile errors and the blocking violations, then run '
            '`assay check` again.',
      ]);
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
+- assay check ------------------------------------------------------------------------------------+
| Preset  core                                                                                     |
| Rules   5                                                                                        |
| Files   0                                                                                        |
+--------------------------------------------------------------------------------------------------+

+- Not judged ---------------------------------------------------------------------------- 1 file -+
|    Line  Code                                                                                    |
|    ------------                                                                                  |
| lib/broken.dart  not judged * 1 compile error                                                    |
| x  1:1   a_code                                                                                  |
|          An error.                                                                               |
+--------------------------------------------------------------------------------------------------+

+- x FAIL -----------------------------------------------------------------------------------------+
| 0 blocking * 0 advisory * 0 of 0 files * 1 not judged                                            |
| -> Next: fix the compile errors, then run `assay check` again.                                   |
+--------------------------------------------------------------------------------------------------+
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

    test('are each printed with their file and their key in a box of their '
        'own, and the verdict says that nothing was judged', () {
      expect(onTerminal.report(misconfigured), '''
╭─ assay check ────────────────────────────────────────────────────────────────────────────────────╮
│ Preset  core (development variant)                                                               │
│ Rules   5                                                                                        │
│ Files   0                                                                                        │
╰──────────────────────────────────────────────────────────────────────────────────────────────────╯

╭─ ✗ Configuration errors ───────────────────────────────────────────────────────────────────── 2 ─╮
│ analysis_options.yaml: assay.rules.avoid_dynamic.max                                             │
│   The rule `avoid_dynamic` has no rule parameter `max`.                                          │
│                                                                                                  │
│ options/shared.yaml                                                                              │
│   The options file is not a map.                                                                 │
╰──────────────────────────────────────────────────────────────────────────────────────────────────╯

╭─ ✗ FAIL ─────────────────────────────────────────────────────────────────────────────────────────╮
│ 2 configuration errors · nothing was judged                                                      │
│ → Next: correct the configuration errors, then run `assay check` again.                          │
╰──────────────────────────────────────────────────────────────────────────────────────────────────╯
''');
    });

    test('are printed in ASCII characters in the plain form', () {
      expect(plain.report(misconfigured), '''
+- assay check ------------------------------------------------------------------------------------+
| Preset  core (development variant)                                                               |
| Rules   5                                                                                        |
| Files   0                                                                                        |
+--------------------------------------------------------------------------------------------------+

+- x Configuration errors --------------------------------------------------------------------- 2 -+
| analysis_options.yaml: assay.rules.avoid_dynamic.max                                             |
|   The rule `avoid_dynamic` has no rule parameter `max`.                                          |
|                                                                                                  |
| options/shared.yaml                                                                              |
|   The options file is not a map.                                                                 |
+--------------------------------------------------------------------------------------------------+

+- x FAIL -----------------------------------------------------------------------------------------+
| 2 configuration errors * nothing was judged                                                      |
| -> Next: correct the configuration errors, then run `assay check` again.                         |
+--------------------------------------------------------------------------------------------------+
''');
    });

    test('are counted in the singular when there is one, and their long '
        'messages are broken between words', () {
      final text =
          const ConsoleReporter(
            style: ConsoleStyle.terminalWithoutColour,
            width: 60,
          ).report(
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

      expect(boxesIn(text)[1].right, '1');
      expect(rowsOfBox(text, '✗ Configuration errors'), [
        'analysis_options.yaml: assay.excluded',
        '  The `assay:` key has no key `excluded`. Its keys are',
        '  `exclude`, `rules` and `cross_file`.',
      ]);
      expect(
        rowsOfBox(text, '✗ FAIL').first,
        '1 configuration error · nothing was judged',
      );
    });
  });

  group('the console report of a judgement that passes', () {
    test('is the head and the verdict, with no empty box and no next '
        'step', () {
      final result = ResultParts(
        preset: 'core',
        rulesOn: _coreRules,
        files: [_judged('lib/clean.dart'), _judged('lib/other.dart')],
      ).result;

      expect(onTerminal.report(result), '''
╭─ assay check ────────────────────────────────────────────────────────────────────────────────────╮
│ Preset  core                                                                                     │
│ Rules   5                                                                                        │
│ Files   2                                                                                        │
╰──────────────────────────────────────────────────────────────────────────────────────────────────╯

╭─ ✓ PASS ─────────────────────────────────────────────────────────────────────────────────────────╮
│ 0 blocking · 0 advisory · 0 of 2 files                                                           │
╰──────────────────────────────────────────────────────────────────────────────────────────────────╯
''');
      expect(titlesIn(plain.report(result)), ['assay check', 'ok PASS']);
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

      expect(rowsOfBox(text, 'Violations').skip(2), [
        'lib/a.dart  1 violation',
        '!  1:1   avoid_late  advisory',
      ]);
      expect(rowsOfBox(text, '✓ PASS'), [
        '0 blocking · 1 advisory · 1 of 2 files',
      ]);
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

      expect(rowsIn(result, 'Violations').skip(2), [
        'lib/source.dart  2 violations',
        '!  1:1   report_named_functions    advisory',
        '✗  3:35  avoid_non_null_assertion  blocking',
      ]);
      expect(rowsIn(result, 'Rules').skip(2), [
        'report_named_functions    advisory      1',
        '  A function has a reported name.',
        '  → Rename the function.',
        '',
        'avoid_non_null_assertion  blocking      1',
        "  The '!' operator throws at run time when the value is null.",
        "  → Handle the null case: test for null, or use '??', '?.' or a "
            'null-check pattern.',
      ]);
      expect(
        rowsIn(result, '✗ FAIL').first,
        '1 blocking · 1 advisory · 1 of 1 file',
      );
    });

    test('passes on the advisory violation alone, in the plain form '
        'too', () async {
      final text = plain.report(await judge('void target() {}\n'));

      expect(rowsOfBox(text, 'Violations').skip(2), [
        'lib/source.dart  1 violation',
        '!  1:1   report_named_functions  advisory',
      ]);
      expect(rowsOfBox(text, 'ok PASS'), [
        '0 blocking * 1 advisory * 1 of 1 file',
      ]);
    });
  });

  group('the verdict line of the console reporter', () {
    test('is the verdict and the counts in one line, without its next '
        'step, as standard error and the GitHub reporter write it', () {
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

    test('the plain form at the width of a page that is no terminal is what '
        'a reporter writes unless it is given a style and a width', () {
      expect(const ConsoleReporter().style, ConsoleStyle.plain);
      expect(const ConsoleReporter().width, 100);
    });

    test('the form for a terminal without colour holds no escape code', () {
      expect(onTerminal.report(everything), isNot(contains('\x1B')));
    });

    test('the form for a terminal colours the box of a failing verdict red, '
        'that of a passing one green and that of the configuration errors '
        'red, the mark and the tier of a blocking violation red and those '
        'of an advisory one yellow, and dims the frames and what is '
        'secondary', () {
      const terminal = ConsoleStyle.terminal;
      const coloured = ConsoleReporter(style: terminal);
      final failing = coloured.report(everything);
      final passing = coloured.report(
        ResultParts(preset: 'core', files: [_judged('lib/a.dart')]).result,
      );

      expect(
        failing,
        contains(
          '${terminal.red('╭─')} ${terminal.bold(terminal.red('✗ FAIL'))} ',
        ),
      );
      expect(
        passing,
        contains(
          '${terminal.green('╭─')} ${terminal.bold(terminal.green('✓ PASS'))} ',
        ),
      );
      expect(
        failing,
        contains(
          '${terminal.red('╭─')} '
          '${terminal.bold(terminal.red('✗ Configuration errors'))} ',
        ),
      );
      expect(
        failing,
        contains(
          '${terminal.red('✗')}  12:9  avoid_dynamic    '
          '${terminal.red('blocking')}',
        ),
      );
      expect(
        failing,
        contains(
          '${terminal.yellow('!')}  1:1   max_file_length  '
          '${terminal.yellow('advisory')}',
        ),
      );
      expect(failing, contains('  ${terminal.dim('→ Name the type.')}'));
      expect(failing, contains(terminal.red('not judged · 1 compile error')));
      expect(
        failing,
        startsWith('${terminal.dim('╭─')} ${terminal.bold('assay check')} '),
      );
      expect(failing, contains('${terminal.dim('│')} '));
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
╭─ assay check ────────────────────────────────────────────────────────────────────────────────────╮
│ Preset        core                                                                               │
│ Rules         0                                                                                  │
│ Files         1 in the given paths                                                               │
│ Switched off  avoid_late                                                                         │
╰──────────────────────────────────────────────────────────────────────────────────────────────────╯

╭─ ✗ Configuration errors ───────────────────────────────────────────────────────────────────── 2 ─╮
│ analysis_options.yaml: assay.rules.avoid_dynamic.max                                             │
│   The rule `avoid_dynamic` has no rule parameter named `max`.                                    │
│                                                                                                  │
│ options/shared.yaml                                                                              │
│   The options file is not a map.                                                                 │
╰──────────────────────────────────────────────────────────────────────────────────────────────────╯

╭─ Not judged ──────────────────────────────────────────────────────────────────────────── 1 file ─╮
│    Line  Code                                                                                    │
│    ────────────────────────                                                                      │
│ lib/broken.dart  not judged · 1 compile error                                                    │
│ ✗  3:15  invalid_assignment                                                                      │
│          A value of type 'String' can't be assigned.                                             │
╰──────────────────────────────────────────────────────────────────────────────────────────────────╯

╭─ Violations ─────────────────────────────────────────────────────────────────────── 2 in 1 file ─╮
│    Line  Rule             Tier                                                                   │
│    ───────────────────────────────                                                               │
│ lib/a.dart  2 violations                                                                         │
│ !  1:1   max_file_length  advisory                                                               │
│ ✗  12:9  avoid_dynamic    blocking                                                               │
╰──────────────────────────────────────────────────────────────────────────────────────────────────╯

╭─ Rules ──────────────────────────────────────────────────────────────────────────────────────────╮
│ Rule             Tier      Count                                                                 │
│ ────────────────────────────────                                                                 │
│ max_file_length  advisory      1                                                                 │
│   The file is too long.                                                                          │
│   → Split the file.                                                                              │
│                                                                                                  │
│ avoid_dynamic    blocking      1                                                                 │
│   The type is dynamic.                                                                           │
│   → Name the type.                                                                               │
╰──────────────────────────────────────────────────────────────────────────────────────────────────╯

╭─ ✗ FAIL ─────────────────────────────────────────────────────────────────────────────────────────╮
│ 2 configuration errors · nothing was judged                                                      │
│ → Next: correct the configuration errors, then run `assay check` again.                          │
╰──────────────────────────────────────────────────────────────────────────────────────────────────╯
''');
    });
  });

  group('the width of the console report', () {
    // A path, a message and a file name of wide characters longer than a
    // line, and an escape code in the text of a project.
    final wide = ResultParts(
      preset: 'core',
      rulesOn: _coreRules,
      rulesOff: ['a_rule_\x1B[31m_switched_off'],
      files: [
        _judged(_longPath),
        _judged('lib/日本語のファイル名前_日本語のファイル名前_日本語.dart'),
        _notJudged('lib/broken\x1B[2J.dart'),
      ],
      compileErrors: [_compileError('lib/broken\x1B[2J.dart')],
      violations: [
        _violation(
          _longPath,
          line: 1234,
          column: 56,
          of: _of(
            'a_rule_with_a_long_name_\x1B[31m',
            message: List.filled(40, 'long').join(' '),
            howToFix: List.filled(40, 'fix').join(' '),
          ),
        ),
        _violation(
          _longPath,
          line: 1,
          column: 1,
          of: _of('a_rule_with_a_long_name_\x1B[31m', message: 'Other.'),
        ),
        _violation(
          'lib/日本語のファイル名前_日本語のファイル名前_日本語.dart',
          line: 2,
          column: 3,
          of: _of('avoid_dynamic', tier: Tier.advisory),
        ),
      ],
    ).result;

    for (final width in [60, 100, 120]) {
      for (final style in ConsoleStyle.values) {
        test('makes every line of a box as wide as its frame, $width '
            'columns, in the form ${style.name}', () {
          final text = ConsoleReporter(style: style, width: width).report(wide);
          final inBoxes = [
            for (final line in text.split('\n'))
              if (RegExp('^(\x1B\\[[0-9]+m)*[╭│╰+|]').hasMatch(line)) line,
          ];

          expect(inBoxes, isNotEmpty);
          expect(_widths(inBoxes.join('\n')), everyElement(width));
          expect(_widths(text), everyElement(lessThanOrEqualTo(width)));
        });
      }
    }

    test('is that of the terminal that standard output is, within bounds, '
        'and that of a page that is no terminal elsewhere', () {
      String topOf(int? columns) => ConsoleReporter(
        style: ConsoleStyle.terminalWithoutColour,
        width: ConsolePage.widthFor(columns),
      ).report(const ResultParts().result).split('\n').first;

      expect(ConsoleStyle.columnsOf(topOf(40)), 60);
      expect(ConsoleStyle.columnsOf(topOf(90)), 90);
      expect(ConsoleStyle.columnsOf(topOf(200)), 120);
      expect(ConsoleStyle.columnsOf(topOf(null)), 100);
    });
  });

  group('the console report of the project-file checks', () {
    test('names the checks that ran and those switched off in the head, '
        'lists the results by file, the checks that failed and the files '
        'not checked, and closes with what the checks read', () {
      expect(plain.report(projectFilesResult()), '''
+- assay project-files ----------------------------------------------------------------------------+
| Preset        strict                                                                             |
| Checks        secret_in_shipped_file, debuggable_app                                             |
| Files         3                                                                                  |
| Switched off  app_backup_allowed                                                                 |
+--------------------------------------------------------------------------------------------------+

+- Violations ---------------------------------------------------------------------- 3 in 3 files -+
|    Line  Rule                    Tier                                                            |
|    --------------------------------------                                                        |
| android/app/src/main/AndroidManifest.xml  1 violation                                            |
| !  3:14  debuggable_app          advisory                                                        |
|                                                                                                  |
| assets/.env  1 violation                                                                         |
| !  2:1   secret_in_shipped_file  advisory                                                        |
|                                                                                                  |
| assets/release.jks  1 violation                                                                  |
| !  1:1   secret_in_shipped_file  advisory                                                        |
+--------------------------------------------------------------------------------------------------+

+- Checks -----------------------------------------------------------------------------------------+
| Check                   Tier      Count                                                          |
| ---------------------------------------                                                          |
| debuggable_app          advisory      1                                                          |
|   The release build of the app can be debugged.                                                  |
|   -> Take android:debuggable out of the manifest.                                                |
|                                                                                                  |
| secret_in_shipped_file  advisory      2                                                          |
|   This is a secret bound to `API_SECRET`, in a file the app ships.                               |
|   -> Keep it out of the app.                                                                     |
+--------------------------------------------------------------------------------------------------+

+- Checks that failed ------------------------------------------------------------------------- 1 -+
| x cleartext_traffic_allowed                                                                      |
|   The check failed with `Bad state: broke`. That is a defect of the check, not of the project.   |
+--------------------------------------------------------------------------------------------------+

+- Not checked -------------------------------------------------------------------------------- 1 -+
| `ios/Runner/Info.plist` is a binary property list, so no check judged it.                        |
+--------------------------------------------------------------------------------------------------+

+- ok PASS ----------------------------------------------------------------------------------------+
| 0 blocking * 3 advisory * 3 of 3 files                                                           |
+--------------------------------------------------------------------------------------------------+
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

const _longPath =
    'lib/features/checkout/presentation/widgets/summary/cards/order_summary_'
    'card_with_a_name_that_goes_on.dart';

/// The columns of each line of [text] that is not empty.
Iterable<int> _widths(String text) => [
  for (final line in text.split('\n'))
    if (line.isNotEmpty) ConsoleStyle.columnsOf(line),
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
