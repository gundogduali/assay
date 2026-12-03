import 'package:assay/assay.dart';
import 'package:test/test.dart';

import '../support/analyzer_host.dart';
import '../support/text_places.dart';

/// The analyzer-host tests of `mutating_cascade_assigned`: a part of the
/// places of its own-harness tests in the `assay_cli` package, which
/// resolve against the whole SDK.
void main() {
  const rule = MutatingCascadeAssigned();

  const source = '''
List<int> withZero(List<int> items) {
  final all = items..add(0);
  return all;
}
''';

  group('mutating_cascade_assigned in the analyzer host', () {
    test('a cascade that adds to a parameter and initializes a variable, '
        'with the message and the how-to-fix text of the rule', () async {
      await inAnalyzerHost(rule, (host) async {
        await host.assertViolations(source, [
          rangeOfText(source, 'items..add(0)'),
        ]);

        final diagnostic = host.violationsAmong(host.result.diagnostics).single;
        expect(diagnostic.message, rule.message);
        expect(diagnostic.correctionMessage, rule.howToFix);
      });
    });

    test('nothing for a cascade on a fresh list, or one that is a '
        'statement', () async {
      await inAnalyzerHost(
        rule,
        (host) => host.assertViolations('''
List<int> withZero(List<int> items) {
  items..add(0);
  return [...items]..add(0);
}
''', []),
      );
    });

    test('the fix copies the list before the cascade', () async {
      String? fixed;
      await inAnalyzerHost(rule, (host) async {
        fixed = await host.fixedAt(source);
      });
      expect(fixed, source.replaceFirst('items..add(0)', '[...items]..add(0)'));
    });
  });
}
