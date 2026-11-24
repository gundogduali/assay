import 'package:assay/assay.dart';
import 'package:test/test.dart';

import '../support/analyzer_host.dart';

/// The analyzer-host tests of `constant_condition`: a part of the
/// places of its own-harness tests in the `assay_cli` package, which
/// resolve against the whole SDK.
void main() {
  const rule = ConstantCondition();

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

  group('constant_condition in the analyzer host', () {
    test('a literal that decides an operation beside a value, with the message '
        'and the how-to-fix text of the rule', () async {
      await inAnalyzerHost(rule, (host) async {
        await host.assertViolations(
          '''
bool run(bool ready) => ready && false;
''',
          [at(1, 34, 'false')],
        );

        final diagnostic = host.violationsAmong(host.result.diagnostics).single;
        expect(diagnostic.message, rule.message);
        expect(diagnostic.correctionMessage, rule.howToFix);
      });
    });

    test('nothing for a literal whose right operand never runs, or literals '
        'only', () async {
      await expectViolations('''
void run(bool ready) {
  print(false && ready);
  print(true || ready);
  print(true && false);
}
''', []);
    });

    test(
      'the fix deletes a literal that does nothing, with its operator',
      () async {
        expect(
          await fixed('''
void run(bool ready) {
  print(true && ready);
}
'''),
          '''
void run(bool ready) {
  print(ready);
}
''',
        );
      },
    );
  });
}
