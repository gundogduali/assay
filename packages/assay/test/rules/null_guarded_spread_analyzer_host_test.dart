import 'package:assay/assay.dart';
import 'package:test/test.dart';

import '../support/analyzer_host.dart';
import '../support/text_places.dart';

/// The analyzer-host tests of `null_guarded_spread`: a part of the places of its
/// own-harness tests in the `assay_cli` package.
void main() {
  const rule = NullGuardedSpread();

  const source = '''
List<int> all(List<int>? extra) => [1, if (extra != null) ...extra];
''';

  group('null_guarded_spread in the analyzer host', () {
    test('reports its violation', () async {
      await inAnalyzerHost(
        rule,
        (host) => host.assertViolations(source, [
          rangeOfText(source, 'if (extra != null) ...extra'),
        ]),
      );
    });

    test('is silent where its precision asks it to be', () async {
      await inAnalyzerHost(
        rule,
        (host) => host.assertViolations('''
List<int> all(List<int>? extra, List<int> fallback) => [
  if (extra != null) ...extra else ...fallback,
  if (extra != null && extra.isNotEmpty) ...extra,
];
''', []),
      );
    });

    test('the fix applies at the violation', () async {
      String? fixed;
      await inAnalyzerHost(rule, (host) async {
        fixed = await host.fixedAt(source);
      });
      expect(fixed, '''
List<int> all(List<int>? extra) => [1, ...?extra];
''');
    });
  });
}
