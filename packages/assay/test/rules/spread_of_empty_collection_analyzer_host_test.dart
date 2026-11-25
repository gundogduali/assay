import 'package:assay/assay.dart';
import 'package:test/test.dart';

import '../support/analyzer_host.dart';
import '../support/text_places.dart';

/// The analyzer-host tests of `spread_of_empty_collection`: a part of the places of its
/// own-harness tests in the `assay_cli` package, which resolve against the
/// whole SDK.
void main() {
  const rule = SpreadOfEmptyCollection();

  const source = '''
List<int> items(List<int> base) => <int>[...base, ...[]];
''';

  group('spread_of_empty_collection in the analyzer host', () {
    test('reports its violation', () async {
      await inAnalyzerHost(
        rule,
        (host) => host.assertViolations(source, [rangeOfText(source, '...[]')]),
      );
    });

    test('is silent where its precision asks it to be', () async {
      await inAnalyzerHost(
        rule,
        (host) => host.assertViolations('''
List<int> items(List<int> base, List<int>? spare) =>
    <int>[...[1], ...base, ...?spare];
''', []),
      );
    });

    test('the fix applies at the violation', () async {
      String? fixed;
      await inAnalyzerHost(rule, (host) async {
        fixed = await host.fixedAt(source);
      });
      expect(fixed, '''
List<int> items(List<int> base) => <int>[...base];
''');
    });
  });
}
