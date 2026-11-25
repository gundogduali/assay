import 'package:assay/assay.dart';
import 'package:assay_cli/assay_cli.dart';
import 'package:test/test.dart';

import '../support/rule_harness.dart';
import '../support/text_places.dart';

void main() {
  const rule = TestFileNotCollected();

  /// A minimal stand-in for the functions of a test package. It is added
  /// after the source of each test, so the lines of the source keep their
  /// numbers.
  const testApi = '''

void group(String description, void Function() body) {}
void test(String description, Object? Function() body) {}
void testWidgets(String description, Object? Function(Object tester) body) {}
void expect(Object? actual, Object? matcher) {}
''';

  /// The violations of the rule in [source], placed at [path], with the
  /// stand-in for the test package below it.
  Future<List<ResultViolation>> violationsAt(
    String path,
    String source, {
    Map<String, String> beside = const {},
  }) => violationsOf(
    rule,
    '$source$testApi',
    placed: Placed(path: path, beside: beside),
  );

  /// A file of tests whose `main` declares a test in a group.
  const tests = '''
void main() {
  group('cart', () {
    test('adds', () => expect(1, 1));
  });
}
''';

  group('test_file_not_collected declares', () {
    test('that it is a blocking Dart rule whose lowest preset is '
        'recommended, with no fix, and the names of the test and group '
        'functions as its parameters', () {
      expect(rule.name, 'test_file_not_collected');
      expect(rule.tier, Tier.blocking);
      expect(rule.scope, RuleScope.dart);
      expect(rule.lowestPreset, Preset.recommended);
      expect(rule.fix, isNull);
      expect(rule.parameterSchema.own.map((parameter) => parameter.name), [
        'test_functions',
        'group_functions',
      ]);
    });

    test('a message and a how-to-fix text of one line each, and the address '
        'of its documentation page', () {
      expect(rule.message, isNot(contains('\n')));
      expect(rule.howToFix, isNot(contains('\n')));
      expect(rule.documentationAddress.pathSegments.last, rule.name);
    });
  });

  group('test_file_not_collected reports', () {
    test('a file of the test directory whose main declares tests and whose '
        'name does not end in _test.dart, at the name of main, with the '
        'message and the how-to-fix text of the rule', () async {
      final violations = await violationsAt('test/cart_tests.dart', tests);

      expect(violations, [
        isViolationOf('test_file_not_collected', rangeOfText(tests, 'main')),
      ]);
      expect(violations.single.message, rule.message);
      expect(violations.single.howToFix, rule.howToFix);
    });

    test('such a file deeper in the test directory and in integration_test, '
        'and a main that declares a test outside of a group', () async {
      expect(await violationsAt('test/models/cart.dart', tests), hasLength(1));
      expect(
        await violationsAt('integration_test/app.dart', '''
void main() {
  testWidgets('starts', (tester) => expect(1, 1));
}
'''),
        hasLength(1),
      );
    });
  });

  group('test_file_not_collected does not report', () {
    test('a file whose name ends in _test.dart', () async {
      expect(await violationsAt('test/cart_test.dart', tests), isEmpty);
    });

    test('a file outside the test directories, in lib or in tool', () async {
      expect(await violationsAt('lib/cart.dart', tests), isEmpty);
      expect(await violationsAt('tool/cart.dart', tests), isEmpty);
      expect(await violationsAt('test_driver/app.dart', tests), isEmpty);
    });

    test('a helper of the tests without a main, a fixture whose main starts '
        'a program, and a file that gathers the main of other files', () async {
      expect(
        await violationsAt('test/support/helpers.dart', '''
void shouldAdd() => test('adds', () => expect(1, 1));
'''),
        isEmpty,
      );
      expect(
        await violationsAt('test/fixtures/app.dart', '''
void main() => print('serving');
'''),
        isEmpty,
      );
      expect(
        await violationsAt(
          'test/all.dart',
          '''
import 'cart_test.dart' as cart;

void main() {
  group('cart', cart.main);
  cart.main();
}
''',
          beside: {'test/cart_test.dart': 'void main() {}\n'},
        ),
        isEmpty,
      );
    });

    test('a call of a method or a local function named test', () async {
      expect(
        await violationsAt('test/runner.dart', '''
class Suite {
  void test(String name, void Function() body) {}
}

void main() {
  Suite().test('x', () {});
  void group(String name, void Function() body) {}
  group('y', () {});
}
'''),
        isEmpty,
      );
    });
  });
}
