import 'package:assay/assay.dart';
import 'package:test/test.dart';

import '../support/analyzer_host.dart';

/// The analyzer-host tests of `null_into_non_nullable_future`: a part of the places of its
/// own-harness tests in the `assay_cli` package, which resolve against the
/// whole SDK.
void main() {
  const rule = NullIntoNonNullableFuture();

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

  group('null_into_non_nullable_future in the analyzer host', () {
    test('a nullable value given to Future<int>.value, with the message '
        'and the how-to-fix text of the rule', () async {
      await inAnalyzerHost(rule, (host) async {
        await host.assertViolations(
          '''
Future<int> cached(int? last) => Future<int>.value(last);
''',
          [at(1, 52, 'last')],
        );

        final diagnostic = host.violationsAmong(host.result.diagnostics).single;
        expect(diagnostic.message, rule.message);
        expect(diagnostic.correctionMessage, rule.howToFix);
      });
    });

    test('nothing for a value that is not nullable and a future of a '
        'nullable type', () async {
      await expectViolations('''
void run(int count, int? maybe) {
  Future<int>.value(count);
  Future<int?>.value(maybe);
}
''', []);
    });
  });
}
