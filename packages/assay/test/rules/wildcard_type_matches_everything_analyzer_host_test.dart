import 'package:assay/assay.dart';
import 'package:test/test.dart';

import '../support/analyzer_host.dart';
import '../support/text_places.dart';

/// The analyzer-host tests of `wildcard_type_matches_everything`: a part of the places of its
/// own-harness tests in the `assay_cli` package.
void main() {
  const rule = WildcardTypeMatchesEverything();

  const source = '''
int describe(Object value) => switch (value) {
  Object _ => 1,
};
''';

  group('wildcard_type_matches_everything in the analyzer host', () {
    test('reports its violation', () async {
      await inAnalyzerHost(
        rule,
        (host) => host.assertViolations(source, [
          rangeOfText(source, 'Object', inside: 'Object _'),
        ]),
      );
    });

    test('is silent where its precision asks it to be', () async {
      await inAnalyzerHost(
        rule,
        (host) => host.assertViolations('''
int describe(Object? value) {
  final (int _, b) = (1, 2);
  return switch (value) {
    Object _ => b,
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
  _ => 1,
};
''');
    });
  });
}
