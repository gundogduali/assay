import 'package:assay/assay.dart';
import 'package:test/test.dart';

import '../support/analyzer_host.dart';
import '../support/text_places.dart';

/// The analyzer-host tests of `loop_exits_on_first_pass`: a part of the places of its
/// own-harness tests in the `assay_cli` package, which resolve against the
/// whole SDK.
void main() {
  const rule = LoopExitsOnFirstPass();

  /// Asserts that the rule reports [source] exactly at the first appearance
  /// of each of [texts].
  Future<void> expectViolations(String source, List<String> texts) =>
      inAnalyzerHost(
        rule,
        (host) => host.assertViolations(source, [
          for (final text in texts) rangeOfText(source, text),
        ]),
      );

  group('loop_exits_on_first_pass in the analyzer host', () {
    test('a loop whose body tests its element and then breaks', () async {
      await expectViolations(
        '''
void mark(List<int> items) {
  for (final item in items) {
    if (item > 0) print(item);
    break;
  }
}
''',
        ['break;'],
      );
    });

    test(
      'nothing for a break under a condition and a loop that takes its first element',
      () async {
        await expectViolations('''
int? first(List<int> items) {
  for (final item in items) {
    if (item > 0) break;
  }
  for (final item in items) {
    return item;
  }
  return null;
}
''', []);
      },
    );
  });
}
