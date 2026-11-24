import 'package:assay/assay.dart';
import 'package:test/test.dart';

import '../support/analyzer_host.dart';
import '../support/text_places.dart';

/// The analyzer-host tests of `constant_index_in_indexed_loop`: a part of the places of its
/// own-harness tests in the `assay_cli` package, which resolve against the
/// whole SDK.
void main() {
  const rule = ConstantIndexInIndexedLoop();

  /// Asserts that the rule reports [source] exactly at the first appearance
  /// of each of [texts].
  Future<void> expectViolations(String source, List<String> texts) =>
      inAnalyzerHost(
        rule,
        (host) => host.assertViolations(source, [
          for (final text in texts) rangeOfText(source, text),
        ]),
      );

  group('constant_index_in_indexed_loop in the analyzer host', () {
    test('a literal index into the list the loop counts through', () async {
      await expectViolations(
        '''
void show(List<int> items) {
  for (var i = 0; i < items.length; i++) {
    print(items[0]);
  }
}
''',
        ['items[0]'],
      );
    });

    test("nothing for an index that is the loop's variable", () async {
      await expectViolations('''
void show(List<int> items) {
  for (var i = 0; i < items.length; i++) {
    print(items[i]);
  }
}
''', []);
    });
  });
}
