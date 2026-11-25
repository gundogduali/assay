import 'package:assay/assay.dart';
import 'package:assay_cli/assay_cli.dart';
import 'package:test/test.dart';

import '../support/rule_harness.dart';
import '../support/text_places.dart';

void main() {
  const rule = EmptyTestGroup();

  /// A minimal stand-in for the functions of a test package. It is added
  /// after the source of each test, so the lines of the source keep their
  /// numbers.
  const testApi = '''

void group(String description, void Function() body, {Object? skip}) {}
void test(String description, Object? Function() body) {}
void testWidgets(String description, Object? Function(Object tester) body) {}
void setUp(void Function() body) {}
void expect(Object? actual, Object? matcher) {}
''';

  /// The violations of the rule in [source], a test file that has the
  /// stand-in for the test package below it, with the files [beside] it.
  Future<List<ResultViolation>> violationsIn(
    String source, {
    Map<String, String> beside = const {},
    Map<String, Object?> parameters = const {},
  }) => violationsOf(
    rule,
    '$source$testApi',
    parameters: parameters,
    placed: Placed(path: 'test/source_test.dart', beside: beside),
  );

  /// A violation that covers the [occurrence] of [text] in [source], or
  /// [text] at the start of the first [inside].
  Matcher reportedAt(
    String source,
    String text, {
    int occurrence = 0,
    String? inside,
  }) => isViolationOf(
    'empty_test_group',
    rangeOfText(source, text, occurrence: occurrence, inside: inside),
  );

  group('empty_test_group declares', () {
    test('that it is an advisory Dart rule whose lowest preset is '
        'recommended, with no fix, and the names of the test and group '
        'functions as its parameters', () {
      expect(rule.name, 'empty_test_group');
      expect(rule.tier, Tier.advisory);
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

  group('empty_test_group reports', () {
    test('a group whose body declares no test, only a set-up, with the '
        'message and the how-to-fix text of the rule', () async {
      const source = '''
void main() {
  group('cart', () {
    setUp(() {});
  });
  group('empty', () {});
}
''';
      final violations = await violationsIn(source);

      expect(violations, [
        reportedAt(source, 'group'),
        reportedAt(source, 'group', occurrence: 1),
      ]);
      expect(violations.first.message, rule.message);
      expect(violations.first.howToFix, rule.howToFix);
    });

    test('the inner group of an outer one, which counts it as a test, and a '
        'group that calls a helper of the file that declares none', () async {
      const source = '''
void prepare() => setUp(() {});

void main() {
  group('outer', () {
    group('inner', () {});
  });
  group('helped', () {
    prepare();
  });
}
''';

      expect(await violationsIn(source), [
        reportedAt(source, 'group', inside: "group('inner'"),
        reportedAt(source, 'group', inside: "group('helped'"),
      ]);
    });

    test('a group skipped with false', () async {
      const source = '''
void main() {
  group('off', () {}, skip: false);
}
''';

      expect(await violationsIn(source), [reportedAt(source, 'group')]);
    });
  });

  group('empty_test_group does not report', () {
    test('a group with a test at any depth, of test and of testWidgets, or '
        'with a group that holds one', () async {
      final violations = await violationsIn('''
void main(List<String> values) {
  group('a', () => test('x', () {}));
  group('b', () {
    for (final value in values) {
      testWidgets('each', (tester) => expect(value, 'a'));
    }
  });
  group('c', () {
    group('d', () => test('y', () {}));
  });
}
''');

      expect(violations, isEmpty);
    });

    test('a group that calls a helper of the file that declares tests, '
        'through another helper, or a helper of another file of the test '
        'side', () async {
      final violations = await violationsIn(
        '''
import 'support/shared.dart';

void addTests() => more();

void more() => test('x', () {});

void main() {
  group('helped', addTestsLater);
  group('local', () => addTests());
  group('shared', () => sharedTests());
}

void addTestsLater() {}
''',
        beside: {'test/support/shared.dart': 'void sharedTests() {}\n'},
      );

      expect(violations, isEmpty);
    });

    test('a group whose body calls a function value it cannot read, such as '
        'a parameter of a function around it', () async {
      final violations = await violationsIn('''
void inGroup(String name, void Function() body) {
  group(name, () {
    body();
  });
}

void main() => inGroup('x', () => test('y', () {}));
''');

      expect(violations, isEmpty);
    });

    test('a group that is skipped, by a reason or by true', () async {
      final violations = await violationsIn('''
void main() {
  group('later', () {}, skip: 'not ready');
  group('off', () {}, skip: true);
}
''');

      expect(violations, isEmpty);
    });

    test('a method or a local function named group, and a call outside the '
        'test side', () async {
      final violations = await violationsIn('''
class Suite {
  void group(String name, void Function() body) {}
}

void main() {
  Suite().group('x', () {});
  void group(String name, void Function() body) {}
  group('y', () {});
}
''');

      expect(violations, isEmpty);
      expect(
        await violationsOf(rule, '''
void group(String name, void Function() body) {}

void main() => group('x', () {});
'''),
        isEmpty,
      );
    });
  });
}
