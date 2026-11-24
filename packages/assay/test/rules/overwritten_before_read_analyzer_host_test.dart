import 'package:assay/assay.dart';
import 'package:test/test.dart';

import '../support/analyzer_host.dart';
import '../support/text_places.dart';

/// The analyzer-host tests of `overwritten_before_read`: a part of the places of its
/// own-harness tests in the `assay_cli` package, which resolve against the
/// whole SDK.
void main() {
  const rule = OverwrittenBeforeRead();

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

  group('overwritten_before_read in the analyzer host', () {
    test('a value replaced before it is read', () async {
      await expectViolations(
        '''
int size(List<int> items) {
  var count = 0;
  count = items.length;
  return count;
}
''',
        ['count = 0'],
      );
    });

    test('nothing for a value read first and one a closure sees', () async {
      await expectViolations('''
int size(List<int> items) {
  var count = 0;
  print(count);
  count = items.length;
  var seen = 0;
  final show = () => seen;
  seen = 1;
  seen = 2;
  return count + show();
}
''', []);
    });

    test('the fix applies at the violation', () async {
      expect(
        await fixed('''
int size(List<int> items) {
  int count = 0;
  count = items.length;
  return count;
}
'''),
        '''
int size(List<int> items) {
  int count;
  count = items.length;
  return count;
}
''',
      );
    });
  });
}
