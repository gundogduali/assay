import 'package:assay/assay.dart';
import 'package:test/test.dart';

import '../support/analyzer_host.dart';
import '../support/text_places.dart';

/// The analyzer-host tests of `keyword_on_wildcard`: a part of the places of its
/// own-harness tests in the `assay_cli` package, which resolve against the
/// whole SDK.
void main() {
  const rule = KeywordOnWildcard();

  const source = '''
int describe(Object value) => switch (value) {
  final int _ => 1,
  _ => 2,
};
''';

  group('keyword_on_wildcard in the analyzer host', () {
    test('reports its violation', () async {
      await inAnalyzerHost(
        rule,
        (host) => host.assertViolations(source, [rangeOfText(source, 'final')]),
      );
    });

    test('is silent where its precision asks it to be', () async {
      await inAnalyzerHost(
        rule,
        (host) => host.assertViolations('''
int describe(Object value, List<int> items) {
  for (final _ in items) {}
  return switch (value) {
    int _ => 1,
    final String text => text.length,
    _ => 2,
  };
}
''', []),
      );
    });

    test('the fix applies at the violation', () async {
      String? fixed;
      await inAnalyzerHost(rule, (host) async {
        fixed = await host.fixedAt(source);
      });
      expect(fixed, '''
int describe(Object value) => switch (value) {
  int _ => 1,
  _ => 2,
};
''');
    });
  });
}
