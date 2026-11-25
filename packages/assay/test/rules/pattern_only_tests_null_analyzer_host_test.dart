import 'package:assay/assay.dart';
import 'package:test/test.dart';

import '../support/analyzer_host.dart';
import '../support/text_places.dart';

/// The analyzer-host tests of `pattern_only_tests_null`: a part of the places of its
/// own-harness tests in the `assay_cli` package.
void main() {
  const rule = PatternOnlyTestsNull();

  const source = '''
int lengthOf(String? name) {
  if (name case != null) return name.length;
  return 0;
}
''';

  group('pattern_only_tests_null in the analyzer host', () {
    test('reports its violation', () async {
      await inAnalyzerHost(
        rule,
        (host) => host.assertViolations(source, [
          rangeOfText(source, 'case != null'),
        ]),
      );
    });

    test('is silent where its precision asks it to be', () async {
      await inAnalyzerHost(
        rule,
        (host) => host.assertViolations('''
void describe(Object? value) {
  if (value case final bound?) print(bound);
  if (value case int _?) print(value);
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
int lengthOf(String? name) {
  if (name != null) return name.length;
  return 0;
}
''');
    });
  });
}
