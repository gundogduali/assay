import 'package:assay/assay.dart';
import 'package:test/test.dart';

import '../support/analyzer_host.dart';

/// The analyzer-host tests of `empty_test_group`: a part of the places of
/// its own-harness tests in the `assay_cli` package.
void main() {
  const rule = EmptyTestGroup();

  /// A minimal stand-in for the functions of a test package. It is added
  /// after the source of each test, so the lines of the source keep their
  /// numbers.
  const testApi = '''

void group(String description, void Function() body) {}
void test(String description, Object? Function() body) {}
void setUp(void Function() body) {}
''';

  group('empty_test_group in the analyzer host', () {
    test('a group that declares no test, with the message and the how-to-fix '
        'text of the rule, and nothing for one whose helper declares a '
        'test', () async {
      const source = '''
void shared() => test('x', () {});

void main() {
  group('empty', () => setUp(() {}));
  group('helped', () => shared());
}
$testApi''';
      await inAnalyzerHost(rule, (host) async {
        final violations = await host.violationsAt(
          'test/source_test.dart',
          source,
        );

        expect(violations.map((violation) => violation.offset), [
          source.indexOf("group('empty'"),
        ]);
        expect(violations.single.message, rule.message);
        expect(violations.single.correctionMessage, rule.howToFix);
      });
    });
  });
}
