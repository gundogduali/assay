import 'package:assay/assay.dart';
import 'package:test/test.dart';

import '../support/analyzer_host.dart';
import '../support/text_places.dart';

/// The analyzer-host tests of `for_loop_updates_wrong_variable`: a part of the places of its
/// own-harness tests in the `assay_cli` package, which resolve against the
/// whole SDK.
void main() {
  const rule = ForLoopUpdatesWrongVariable();

  /// Asserts that the rule reports [source] exactly at the first appearance
  /// of each of [texts].
  Future<void> expectViolations(String source, List<String> texts) =>
      inAnalyzerHost(
        rule,
        (host) => host.assertViolations(source, [
          for (final text in texts) rangeOfText(source, text),
        ]),
      );

  group('for_loop_updates_wrong_variable in the analyzer host', () {
    test(
      'a loop whose update misses the variable its condition tests',
      () async {
        await expectViolations(
          '''
void walk(int n) {
  var j = 0;
  for (var i = 0; i < n; j++) {
    print(j);
  }
}
''',
          ['j++'],
        );
      },
    );

    test('nothing for a loop whose body changes the tested variable', () async {
      await expectViolations('''
void walk(int n) {
  var j = 0;
  for (var i = 0; i < n; j++) {
    i += j;
  }
}
''', []);
    });
  });
}
