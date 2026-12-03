import 'package:assay/assay.dart';
import 'package:test/test.dart';

import '../support/analyzer_host.dart';
import '../support/text_places.dart';

/// The analyzer-host tests of `remainder_for_wrapping`: a part of the
/// places of its own-harness tests in the `assay_cli` package, which
/// resolve against the whole SDK.
void main() {
  const rule = RemainderForWrapping();

  const source = '''
int previous(int index, int count) => (index - 1).remainder(count);
''';

  group('remainder_for_wrapping in the analyzer host', () {
    test('a remainder of an int that a subtraction gives, with the message '
        'and the how-to-fix text of the rule', () async {
      await inAnalyzerHost(rule, (host) async {
        await host.assertViolations(source, [
          rangeOfText(source, '(index - 1).remainder(count)'),
        ]);

        final diagnostic = host.violationsAmong(host.result.diagnostics).single;
        expect(diagnostic.message, rule.message);
        expect(diagnostic.correctionMessage, rule.howToFix);
      });
    });

    test('nothing for a remainder of a sum or a %', () async {
      await inAnalyzerHost(
        rule,
        (host) => host.assertViolations('''
int next(int index, int count) => (index + 1).remainder(count);

int previous(int index, int count) => (index - 1) % count;
''', []),
      );
    });

    test("the fix writes '%'", () async {
      String? fixed;
      await inAnalyzerHost(rule, (host) async {
        fixed = await host.fixedAt(source);
      });
      expect(
        fixed,
        source.replaceFirst(
          '(index - 1).remainder(count)',
          '(index - 1) % count',
        ),
      );
    });
  });
}
