import 'package:assay/assay.dart';
import 'package:test/test.dart';

import '../support/analyzer_host.dart';

/// The analyzer-host tests of `catch_all_case_on_closed_type`: a part of the places of its
/// own-harness tests in the `assay_cli` package, which resolve against the
/// whole SDK.
void main() {
  const rule = CatchAllCaseOnClosedType();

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

  group('catch_all_case_on_closed_type in the analyzer host', () {
    test('a _ on an enum that stands in for one value, with the message '
        'and the how-to-fix text of the rule', () async {
      await inAnalyzerHost(rule, (host) async {
        await host.assertViolations(
          '''
enum Color { red, green, blue }

int run(Color color) => switch (color) {
  Color.red => 1,
  Color.green => 2,
  _ => 3,
};
''',
          [at(6, 3, '_')],
        );

        final diagnostic = host.violationsAmong(host.result.diagnostics).single;
        expect(diagnostic.message, rule.message);
        expect(diagnostic.correctionMessage, rule.howToFix);
      });
    });

    test('nothing for a _ that stands in for three values, or the default '
        'of a switch statement on an enum', () async {
      await expectViolations('''
enum Color { red, green, blue, cyan }

void run(Color color) {
  print(switch (color) { Color.red => 1, _ => 2 });
  switch (color) {
    case Color.red:
    case Color.green:
      print(1);
    default:
      print(2);
  }
}
''', []);
    });
  });
}
