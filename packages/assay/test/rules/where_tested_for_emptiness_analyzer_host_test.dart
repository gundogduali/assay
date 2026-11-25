import 'package:assay/assay.dart';
import 'package:test/test.dart';

import '../support/analyzer_host.dart';
import '../support/text_places.dart';

/// The analyzer-host tests of `where_tested_for_emptiness`: a part of the
/// places of its own-harness tests in the `assay_cli` package, which
/// resolve against the whole SDK.
void main() {
  const rule = WhereTestedForEmptiness();

  const source = '''
bool anyLarge(List<int> sizes) => sizes.where((size) => size > 9).isNotEmpty;
''';

  group('where_tested_for_emptiness in the analyzer host', () {
    test('reports its violation', () async {
      await inAnalyzerHost(
        rule,
        (host) => host.assertViolations(source, [
          rangeOfText(source, 'sizes.where((size) => size > 9).isNotEmpty'),
        ]),
      );
    });

    test('is silent where its precision asks it to be', () async {
      await inAnalyzerHost(
        rule,
        (host) => host.assertViolations('''
bool check(List<int>? sizes, List<Object> things) =>
    (sizes?.where((size) => size > 9).isEmpty ?? true) ||
    things.whereType<int>().isEmpty;
''', []),
      );
    });

    test('the fix applies at the violation', () async {
      String? fixed;
      await inAnalyzerHost(rule, (host) async {
        fixed = await host.fixedAt(source);
      });
      expect(fixed, '''
bool anyLarge(List<int> sizes) => sizes.any((size) => size > 9);
''');
    });
  });
}
