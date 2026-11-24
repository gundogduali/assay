import 'package:assay/assay.dart';
import 'package:test/test.dart';

import '../support/analyzer_host.dart';

/// The analyzer-host tests of `stringified_async_value`: a part of the places of its
/// own-harness tests in the `assay_cli` package, which resolve against the
/// whole SDK.
void main() {
  const rule = StringifiedAsyncValue();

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

  group('stringified_async_value in the analyzer host', () {
    test('an interpolated stream, with the message and the how-to-fix '
        'text of the rule', () async {
      await inAnalyzerHost(rule, (host) async {
        await host.assertViolations(
          r'''
String shown(Stream<int> counts) => 'Counts: $counts';
''',
          [at(1, 47, 'counts')],
        );

        final diagnostic = host.violationsAmong(host.result.diagnostics).single;
        expect(diagnostic.message, rule.message);
        expect(diagnostic.correctionMessage, rule.howToFix);
      });
    });

    test('nothing for a future interpolated in a function body, which '
        'the SDK lints report', () async {
      await expectViolations(r'''
String shown(Future<int> pending) => 'Pending: $pending';
''', []);
    });
  });
}
