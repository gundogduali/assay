import 'package:assay/assay.dart';
import 'package:test/test.dart';

import '../support/analyzer_host.dart';
import '../support/text_places.dart';

/// The analyzer-host tests of `always_returns_same_constant`: a part of the places of its
/// own-harness tests in the `assay_cli` package, which resolve against the
/// whole SDK.
void main() {
  const rule = AlwaysReturnsSameConstant();

  /// Asserts that the rule reports [source] exactly at the first appearance
  /// of each of [texts].
  Future<void> expectViolations(String source, List<String> texts) =>
      inAnalyzerHost(
        rule,
        (host) => host.assertViolations(source, [
          for (final text in texts) rangeOfText(source, text),
        ]),
      );

  group('always_returns_same_constant in the analyzer host', () {
    test('conditions that all return the same literal', () async {
      await expectViolations(
        '''
bool isValid(int value) {
  if (value > 0) return true;
  return true;
}
''',
        ['isValid'],
      );
    });

    test('nothing for a body with another statement', () async {
      await expectViolations('''
bool load(bool cached) {
  if (cached) return true;
  print(cached);
  return true;
}
''', []);
    });
  });
}
