import 'package:assay/assay.dart';
import 'package:assay_cli/assay_cli.dart';
import 'package:test/test.dart';

import '../support/rule_harness.dart';
import '../support/text_places.dart';

void main() {
  const rule = DuplicateTestName();

  /// A minimal stand-in for the functions of a test package. It is added
  /// after the source of each test, so the lines of the source keep their
  /// numbers.
  const testApi = '''

void group(String description, void Function() body) {}
void test(String description, Object? Function() body) {}
void testWidgets(String description, Object? Function(Object tester) body) {}
void blocTest(String description, {Object? Function()? build}) {}
void expect(Object? actual, Object? matcher) {}
''';

  /// The violations of the rule in [source], a test file that has the
  /// stand-in for the test package below it.
  Future<List<ResultViolation>> violationsIn(
    String source, {
    Map<String, Object?> parameters = const {},
  }) => violationsOf(
    rule,
    '$source$testApi',
    parameters: parameters,
    placed: const Placed(path: 'test/source_test.dart'),
  );

  /// A violation that covers the [occurrence] of [text] in [source].
  Matcher reportedAt(String source, String text, {int occurrence = 1}) =>
      isViolationOf(
        'duplicate_test_name',
        rangeOfText(source, text, occurrence: occurrence),
      );

  group('duplicate_test_name declares', () {
    test('that it is an advisory Dart rule whose lowest preset is '
        'recommended, with no fix, and the names of the test and group '
        'functions as its parameters', () {
      expect(rule.name, 'duplicate_test_name');
      expect(rule.tier, Tier.advisory);
      expect(rule.scope, RuleScope.dart);
      expect(rule.lowestPreset, Preset.recommended);
      expect(rule.fix, isNull);
      expect(
        {
          for (final parameter in rule.parameterSchema.own)
            parameter.name: parameter.defaultValue,
        },
        {
          'test_functions': ['test', 'testWidgets', 'blocTest'],
          'group_functions': ['group'],
        },
      );
    });

    test('a message and a how-to-fix text of one line each, and the address '
        'of its documentation page', () {
      expect(rule.message, isNot(contains('\n')));
      expect(rule.howToFix, isNot(contains('\n')));
      expect(rule.documentationAddress.pathSegments.last, rule.name);
    });
  });

  group('duplicate_test_name reports', () {
    test('a test with the name of an earlier test of the same group, of '
        'test and of testWidgets alike, with the message and the how-to-fix '
        'text of the rule', () async {
      const source = '''
void main() {
  group('cart', () {
    test('adds', () => expect(1, 1));
    test('removes', () => expect(1, 1));
    testWidgets('adds', (tester) => expect(1, 1));
  });
}
''';
      final violations = await violationsIn(source);

      expect(violations, [reportedAt(source, "'adds'")]);
      expect(violations.single.message, rule.message);
      expect(violations.single.howToFix, rule.howToFix);
    });

    test('a repeated name at the top of main, of blocTest too, and a test '
        'of a group with the name of a test of an earlier group of one name '
        'beside it, which the runner names alike', () async {
      const source = '''
void main() {
  test('loads', () {});
  test('loads', () {});
  blocTest('emits', build: () => 1);
  blocTest('emits', build: () => 2);
  group('sync', () => test('a', () {}));
  group('sync', () {
    test('a', () {});
  });
}
''';
      final violations = await violationsIn(source);

      expect(violations, [
        reportedAt(source, "'loads'"),
        reportedAt(source, "'emits'"),
        reportedAt(source, "'a'"),
      ]);
    });

    test('the names that the parameters add', () async {
      const source = '''
void check(String description, void Function() body) {}

void main() {
  check('works', () {});
  check('works', () {});
}
''';

      expect(
        await violationsIn(
          source,
          parameters: {
            'test_functions': ['check'],
          },
        ),
        [reportedAt(source, "'works'")],
      );
    });
  });

  group('duplicate_test_name does not report', () {
    test('the same name in two groups, a test and a group of one name, '
        'nor two groups of one name whose tests have names of their '
        'own', () async {
      final violations = await violationsIn('''
void main() {
  group('a', () => test('works', () {}));
  group('b', () => test('works', () {}));
  test('sync', () {});
  group('sync', () => test('c', () {}));
  group('split', () => test('first', () {}));
  group('split', () => test('second', () {}));
}
''');

      expect(violations, isEmpty);
    });

    test('two tests of one name in the branches of an if, of which one '
        'runs, nor tests in a loop or a closure', () async {
      final violations = await violationsIn('''
void main(List<String> arguments) {
  if (arguments.isEmpty) {
    test('works', () {});
  } else {
    test('works', () {});
  }
  for (final argument in arguments) {
    test('each', () => expect(argument, isNotNull));
  }
  test('outer', () {});
  void later() => test('outer', () {});
  later();
}

const isNotNull = Object();
''');

      expect(violations, isEmpty);
    });

    test('names that are computed, and a method or a local function named '
        'like a test function', () async {
      final violations = await violationsIn(r'''
class Runner {
  void test(String name, void Function() body) {}
}

void main() {
  const name = 'x';
  test('$name works', () {});
  test('$name works', () {});
  final runner = Runner();
  runner.test('same', () {});
  runner.test('same', () {});
  void group(String name, void Function() body) {}
  group('local', () {});
  group('local', () {});
}
''');

      expect(violations, isEmpty);
    });

    test('a call of a test function outside the test side', () async {
      final violations = await violationsOf(rule, '''
void test(String description, void Function() body) {}

void main() {
  test('same', () {});
  test('same', () {});
}
''');

      expect(violations, isEmpty);
    });
  });
}
