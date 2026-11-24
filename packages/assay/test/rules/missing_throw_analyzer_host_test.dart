import 'package:assay/assay.dart';
import 'package:test/test.dart';

import '../support/analyzer_host.dart';
import '../support/text_places.dart';

/// The analyzer-host tests of `missing_throw`: a part of the places of its
/// own-harness tests in the `assay_cli` package, which resolve against the
/// whole SDK.
void main() {
  const rule = MissingThrow();

  /// Asserts that the rule reports [source] exactly at the first appearance
  /// of each of [texts].
  Future<void> expectViolations(String source, List<String> texts) =>
      inAnalyzerHost(
        rule,
        (host) => host.assertViolations(source, [
          for (final text in texts) rangeOfText(source, text),
        ]),
      );

  /// [source] as the fix leaves it, applied at the violation that is [at]
  /// in source order, or `null` where no fix is offered there.
  Future<String?> fixed(String source, {int at = 0}) async {
    String? text;
    await inAnalyzerHost(rule, (host) async {
      text = await host.fixedAt(source, at: at);
    });
    return text;
  }

  group('missing_throw in the analyzer host', () {
    test('an error created and dropped', () async {
      await expectViolations(
        '''
class Broken implements Exception {}

void check(int count) {
  if (count < 0) Broken();
}
''',
        ['Broken()'],
      );
    });

    test('nothing for a thrown error and another object dropped', () async {
      await expectViolations('''
class Broken implements Exception {}

void check(int count) {
  if (count < 0) throw Broken();
  Object();
}
''', []);
    });

    test('the fix applies at the violation', () async {
      expect(
        await fixed('''
class Broken implements Exception {}

void check(int count) {
  if (count < 0) Broken();
}
'''),
        '''
class Broken implements Exception {}

void check(int count) {
  if (count < 0) throw Broken();
}
''',
      );
    });
  });
}
