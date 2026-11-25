import 'package:assay/assay.dart';
import 'package:test/test.dart';

import '../support/analyzer_host.dart';

/// The analyzer-host tests of `duplicate_test_assertion`: a part of the
/// places of its own-harness tests in the `assay_cli` package.
///
/// The project of the analyzer's rule-testing package is named `test`, so
/// its `lib` directory reads as a test framework's here: the stand-in for
/// `expect` below each source is one.
void main() {
  const rule = DuplicateTestAssertion();

  /// A minimal stand-in for `expect`. It is added after the source of each
  /// test, so the lines of the source keep their numbers.
  const testApi = '''

void expect(Object? actual, Object? matcher) {}
''';

  /// The range of [text], which starts at [line]:[column] and stays on that
  /// line.
  ViolationRange at(int line, int column, String text) => ViolationRange(
    startLine: line,
    startColumn: column,
    endLine: line,
    endColumn: column + text.length,
  );

  group('duplicate_test_assertion in the analyzer host', () {
    test('an assertion that repeats an earlier one, with the message and the '
        'how-to-fix text of the rule, and nothing after a call', () async {
      await inAnalyzerHost(rule, (host) async {
        await host.assertViolations(
          '''
void check(List<int> values) {
  expect(values.length, 0);
  expect(values.length, 0);
  values.add(1);
  expect(values.length, 1);
  values.removeLast();
  expect(values.length, 1);
}
$testApi''',
          [at(3, 3, 'expect(values.length, 0);')],
        );

        final diagnostic = host.violationsAmong(host.result.diagnostics).single;
        expect(diagnostic.message, rule.message);
        expect(diagnostic.correctionMessage, rule.howToFix);
      });
    });

    test('the fix deletes the repeat', () async {
      await inAnalyzerHost(rule, (host) async {
        expect(
          await host.fixedAt('''
void check(int total) {
  expect(total, 3);
  expect(total, 3);
}
$testApi'''),
          '''
void check(int total) {
  expect(total, 3);
}
$testApi''',
        );
      });
    });
  });
}
