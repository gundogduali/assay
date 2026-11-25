import 'package:assay/assay.dart';
import 'package:test/test.dart';

import '../support/analyzer_host.dart';

/// The analyzer-host tests of `test_file_not_collected`: a part of the
/// places of its own-harness tests in the `assay_cli` package.
void main() {
  const rule = TestFileNotCollected();

  /// A file of tests whose `main` declares a test, with a stand-in for the
  /// functions of a test package below it.
  const tests = '''
void main() {
  test('adds', () {});
}

void test(String description, Object? Function() body) {}
''';

  group('test_file_not_collected in the analyzer host', () {
    test('a file of the test directory whose name does not end in '
        '_test.dart, at the name of main, with the message and the how-to-fix '
        'text of the rule, and nothing for one whose name does', () async {
      await inAnalyzerHost(rule, (host) async {
        final violations = await host.violationsAt('test/cart.dart', tests);

        expect(violations.map((violation) => violation.offset), [5]);
        expect(violations.single.length, 'main'.length);
        expect(violations.single.message, rule.message);
        expect(violations.single.correctionMessage, rule.howToFix);
        expect(await host.violationsAt('test/cart_test.dart', tests), isEmpty);
      });
    });
  });
}
