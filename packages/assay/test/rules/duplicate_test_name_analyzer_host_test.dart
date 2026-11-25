import 'package:assay/assay.dart';
import 'package:test/test.dart';

import '../support/analyzer_host.dart';

/// The analyzer-host tests of `duplicate_test_name`: a part of the places of
/// its own-harness tests in the `assay_cli` package.
void main() {
  const rule = DuplicateTestName();

  /// A minimal stand-in for the functions of a test package. It is added
  /// after the source of each test, so the lines of the source keep their
  /// numbers.
  const testApi = '''

void group(String description, void Function() body) {}
void test(String description, Object? Function() body) {}
''';

  group('duplicate_test_name in the analyzer host', () {
    test('a test with the name of an earlier one of its group, and of a test '
        'of an earlier group of one name, with the message and the how-to-fix '
        'text of the rule, and nothing for the branches of an if', () async {
      const source = '''
void main(List<String> arguments) {
  group('cart', () {
    test('adds', () {});
    test('adds', () {});
  });
  group('cart', () => test('x', () {}));
  group('cart', () => test('x', () {}));
  if (arguments.isEmpty) {
    test('one', () {});
  } else {
    test('one', () {});
  }
}
$testApi''';
      await inAnalyzerHost(rule, (host) async {
        final violations = await host.violationsAt(
          'test/source_test.dart',
          source,
        );

        expect(violations.map((violation) => violation.offset), [
          source.indexOf("'adds'", source.indexOf("'adds'") + 1),
          source.lastIndexOf("'x'"),
        ]);
        expect(violations.map((violation) => violation.message), [
          rule.message,
          rule.message,
        ]);
        expect(violations.first.correctionMessage, rule.howToFix);
      });
    });
  });
}
