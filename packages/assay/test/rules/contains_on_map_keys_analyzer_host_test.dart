import 'package:assay/assay.dart';
import 'package:test/test.dart';

import '../support/analyzer_host.dart';
import '../support/text_places.dart';

/// The analyzer-host tests of `contains_on_map_keys`: a part of the places of its
/// own-harness tests in the `assay_cli` package, which resolve against the
/// whole SDK.
void main() {
  const rule = ContainsOnMapKeys();

  const source = '''
bool has(Map<String, int> prices) => prices.keys.contains('a');
''';

  group('contains_on_map_keys in the analyzer host', () {
    test('reports its violation', () async {
      await inAnalyzerHost(
        rule,
        (host) => host.assertViolations(source, [
          rangeOfText(source, "prices.keys.contains('a')"),
        ]),
      );
    });

    test('is silent where its precision asks it to be', () async {
      await inAnalyzerHost(
        rule,
        (host) => host.assertViolations('''
bool has(Map<String, int> prices, List<String> names) =>
    prices.values.contains(1) || names.contains('a');
''', []),
      );
    });

    test('the fix applies at the violation', () async {
      String? fixed;
      await inAnalyzerHost(rule, (host) async {
        fixed = await host.fixedAt(source);
      });
      expect(fixed, '''
bool has(Map<String, int> prices) => prices.containsKey('a');
''');
    });
  });
}
