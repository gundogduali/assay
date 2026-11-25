import 'package:assay/assay.dart';
import 'package:test/test.dart';

import '../support/analyzer_host.dart';
import '../support/text_places.dart';

/// The analyzer-host tests of `compare_to_for_equality`: a part of the places of its
/// own-harness tests in the `assay_cli` package, which resolve against the
/// whole SDK.
void main() {
  const rule = CompareToForEquality();

  const source = '''
bool same(String a, String b) => a.compareTo(b) == 0;
''';

  group('compare_to_for_equality in the analyzer host', () {
    test('reports its violation', () async {
      await inAnalyzerHost(
        rule,
        (host) => host.assertViolations(source, [
          rangeOfText(source, 'a.compareTo(b) == 0'),
        ]),
      );
    });

    test('is silent where its precision asks it to be', () async {
      await inAnalyzerHost(
        rule,
        (host) => host.assertViolations('''
bool same(double a, double b) => a.compareTo(b) == 0;
bool spans(Duration a, Duration b) => a.compareTo(b) == 0;
''', []),
      );
    });

    test('the fix applies at the violation', () async {
      String? fixed;
      await inAnalyzerHost(rule, (host) async {
        fixed = await host.fixedAt(source);
      });
      expect(fixed, '''
bool same(String a, String b) => a == b;
''');
    });
  });
}
