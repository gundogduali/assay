import 'package:assay/assay.dart';
import 'package:test/test.dart';

import '../support/analyzer_host.dart';
import '../support/text_places.dart';

/// The analyzer-host tests of `foldable_negation`: a part of the places of its
/// own-harness tests in the `assay_cli` package, which resolve against the
/// whole SDK.
void main() {
  const rule = FoldableNegation();

  const source = '''
bool differ(int a, int b) => !(a == b);
''';

  group('foldable_negation in the analyzer host', () {
    test('reports its violation', () async {
      await inAnalyzerHost(
        rule,
        (host) =>
            host.assertViolations(source, [rangeOfText(source, '!(a == b)')]),
      );
    });

    test('is silent where its precision asks it to be', () async {
      await inAnalyzerHost(
        rule,
        (host) => host.assertViolations('''
bool notText(Object value) => !(value is String);
bool small(double ratio) => !(ratio < 1);
bool check(dynamic value) => !!value;
''', []),
      );
    });

    test('the fix applies at the violation', () async {
      String? fixed;
      await inAnalyzerHost(rule, (host) async {
        fixed = await host.fixedAt(source);
      });
      expect(fixed, '''
bool differ(int a, int b) => a != b;
''');
    });
  });
}
