import 'package:assay/assay.dart';
import 'package:test/test.dart';

import '../support/analyzer_host.dart';

/// The analyzer-host tests of `assignment_as_condition`: a part of the
/// places of its own-harness tests in the `assay_cli` package, which
/// resolve against the whole SDK.
void main() {
  const rule = AssignmentAsCondition();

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

  group('assignment_as_condition in the analyzer host', () {
    test('an if whose condition assigns a bool, at the assignment, with the '
        'message and the how-to-fix text of the rule', () async {
      await inAnalyzerHost(rule, (host) async {
        await host.assertViolations(
          '''
void run(bool done) {
  if (done = true) print('done');
}
''',
          [at(2, 7, 'done = true')],
        );

        final diagnostic = host.violationsAmong(host.result.diagnostics).single;
        expect(diagnostic.message, rule.message);
        expect(diagnostic.correctionMessage, rule.howToFix);
      });
    });

    test('nothing for an assignment inside a comparison, or a compound '
        'assignment', () async {
      await expectViolations('''
int? read() => null;

void run(bool? cached) {
  int? line;
  while ((line = read()) != null) {
    print(line);
  }
  if (cached ??= true) print(cached);
}
''', []);
    });
  });
}
