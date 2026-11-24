import 'package:assay/assay.dart';
import 'package:test/test.dart';

import '../support/analyzer_host.dart';

/// The analyzer-host tests of `duplicate_pattern_alternative`: a part of the
/// places of its own-harness tests in the `assay_cli` package, which
/// resolve against the whole SDK.
void main() {
  const rule = DuplicatePatternAlternative();

  /// The range of [text], which starts at [line]:[column] and stays on that
  /// line.
  ViolationRange at(int line, int column, String text) => ViolationRange(
    startLine: line,
    startColumn: column,
    endLine: line,
    endColumn: column + text.length,
  );

  /// Asserts that the rule reports [source] at exactly [places].
  Future<void> expectViolations(String source, List<ViolationRange> places) =>
      inAnalyzerHost(rule, (host) => host.assertViolations(source, places));

  /// [source] as the fix leaves it, applied at the violation that is [at]
  /// in source order, or `null` where no fix is offered there.
  Future<String?> fixed(String source, {int at = 0}) async {
    String? text;
    await inAnalyzerHost(rule, (host) async {
      text = await host.fixedAt(source, at: at);
    });
    return text;
  }

  group('duplicate_pattern_alternative in the analyzer host', () {
    test('an operand of || that repeats an earlier one, with the message and '
        'the how-to-fix text of the rule', () async {
      await inAnalyzerHost(rule, (host) async {
        await host.assertViolations(
          '''
String size(int count) => switch (count) {
  1 || 2 || 1 => 'small',
  _ => 'large',
};
''',
          [at(2, 13, '1')],
        );

        final diagnostic = host.violationsAmong(host.result.diagnostics).single;
        expect(diagnostic.message, rule.message);
        expect(diagnostic.correctionMessage, rule.howToFix);
      });
    });

    test(
      'nothing for operands that differ, or that declare a variable',
      () async {
        await expectViolations('''
void run(Object value, int n) {
  if (n case 1 || 2 || 3) print('few');
  if (value case [int x] || [int x]) print(x);
}
''', []);
      },
    );

    test(
      'the fix deletes the repeated operand with the operator before it',
      () async {
        expect(
          await fixed('''
void run(int n) {
  if (n case 1 || 2 || 1) print('few');
}
'''),
          '''
void run(int n) {
  if (n case 1 || 2) print('few');
}
''',
        );
      },
    );
  });
}
