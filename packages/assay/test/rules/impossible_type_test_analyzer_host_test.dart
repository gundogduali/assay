import 'package:assay/assay.dart';
import 'package:test/test.dart';

import '../support/analyzer_host.dart';

/// The analyzer-host tests of `impossible_type_test`: a part of the places of its
/// own-harness tests in the `assay_cli` package, which resolve against the
/// whole SDK.
void main() {
  const rule = ImpossibleTypeTest();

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

  group('impossible_type_test in the analyzer host', () {
    test('an is of an int for a String, with the message and the '
        'how-to-fix text of the rule', () async {
      await inAnalyzerHost(rule, (host) async {
        await host.assertViolations(
          '''
bool check(int count) => count is String;
''',
          [at(1, 26, 'count is String')],
        );

        final diagnostic = host.violationsAmong(host.result.diagnostics).single;
        expect(diagnostic.message, rule.message);
        expect(diagnostic.correctionMessage, rule.howToFix);
      });
    });

    test('nothing between an int and a double, or where both sides can '
        'be null', () async {
      await expectViolations('''
void run(int count, String? text) {
  print(count is double);
  print(text is int?);
}
''', []);
    });
  });
}
