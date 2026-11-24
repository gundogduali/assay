import 'package:assay/assay.dart';
import 'package:test/test.dart';

import '../support/analyzer_host.dart';
import '../support/text_places.dart';

/// The analyzer-host tests of `always_returns_null`: a part of the places of its
/// own-harness tests in the `assay_cli` package, which resolve against the
/// whole SDK.
void main() {
  const rule = AlwaysReturnsNull();

  /// Asserts that the rule reports [source] exactly at the first appearance
  /// of each of [texts].
  Future<void> expectViolations(String source, List<String> texts) =>
      inAnalyzerHost(
        rule,
        (host) => host.assertViolations(source, [
          for (final text in texts) rangeOfText(source, text),
        ]),
      );

  group('always_returns_null in the analyzer host', () {
    test('a function that returns null on every way out', () async {
      await expectViolations(
        '''
int? find(List<int> items) {
  if (items.isEmpty) return null;
  return null;
}
''',
        ['find'],
      );
    });

    test(
      'nothing for a function that returns a value on one way and a member of an open class',
      () async {
        await expectViolations('''
int? find(List<int> items) {
  if (items.isEmpty) return null;
  return items.length;
}

class Base {
  int? hint() => null;
}
''', []);
      },
    );
  });
}
