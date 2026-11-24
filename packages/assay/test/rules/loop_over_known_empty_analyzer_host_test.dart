import 'package:assay/assay.dart';
import 'package:test/test.dart';

import '../support/analyzer_host.dart';
import '../support/text_places.dart';

/// The analyzer-host tests of `loop_over_known_empty`: a part of the places of its
/// own-harness tests in the `assay_cli` package, which resolve against the
/// whole SDK.
void main() {
  const rule = LoopOverKnownEmpty();

  /// Asserts that the rule reports [source] exactly at the first appearance
  /// of each of [texts].
  Future<void> expectViolations(String source, List<String> texts) =>
      inAnalyzerHost(
        rule,
        (host) => host.assertViolations(source, [
          for (final text in texts) rangeOfText(source, text),
        ]),
      );

  group('loop_over_known_empty in the analyzer host', () {
    test('a loop over a list found empty', () async {
      await expectViolations(
        '''
void show(List<int> items) {
  if (items.isEmpty) {
    for (final item in items) {
      print(item);
    }
  }
}
''',
        ['for (final item in items)'],
      );
    });

    test('nothing for a loop after a call', () async {
      await expectViolations('''
void show(List<int> items) {
  if (items.isEmpty) {
    items.add(1);
    for (final item in items) {
      print(item);
    }
  }
}
''', []);
    });
  });
}
