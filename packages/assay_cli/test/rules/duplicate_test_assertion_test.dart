import 'package:assay/assay.dart';
import 'package:assay_cli/assay_cli.dart';
import 'package:test/test.dart';

import '../support/rule_harness.dart';
import '../support/text_places.dart';

void main() {
  const rule = DuplicateTestAssertion();

  /// A minimal stand-in for the functions of a test package. It is added
  /// after the source of each test, so the lines of the source keep their
  /// numbers.
  const testApi = '''

void test(String description, Object? Function() body) {}
void expect(Object? actual, Object? matcher, {String? reason}) {}
Future<void> expectLater(Object? actual, Object? matcher) async {}
Object? equals(Object? expected) => expected;
Object? hasLength(Object? length) => length;
Object? throwsA(Object? matcher) => matcher;
Object? emits(Object? value) => value;
const isTrue = true;
const throwsStateError = Object();
''';

  /// The violations of the rule in [source], a test file that has the
  /// stand-in for the test package below it.
  Future<List<ResultViolation>> violationsIn(String source) => violationsOf(
    rule,
    '$source$testApi',
    placed: const Placed(path: 'test/source_test.dart'),
  );

  /// [source] as the fix leaves it, without the stand-in.
  Future<String> fixed(String source) async {
    final after = await fixedSource(
      rule,
      '$source$testApi',
      placed: const Placed(path: 'test/source_test.dart'),
    );
    return after.replaceFirst(testApi, '');
  }

  /// A violation that covers the [occurrence] of [text] in [source].
  Matcher reportedAt(String source, String text, {int occurrence = 1}) =>
      isViolationOf(
        'duplicate_test_assertion',
        rangeOfText(source, text, occurrence: occurrence),
      );

  group('duplicate_test_assertion declares', () {
    test('that it is an advisory Dart rule whose lowest preset is '
        'recommended, with a fix', () {
      expect(rule.name, 'duplicate_test_assertion');
      expect(rule.tier, Tier.advisory);
      expect(rule.scope, RuleScope.dart);
      expect(rule.lowestPreset, Preset.recommended);
      expect(rule.fix.description, 'Delete the repeated assertion');
      expect(rule.parameterSchema.own, isEmpty);
    });

    test('a message and a how-to-fix text of one line each, and the address '
        'of its documentation page', () {
      expect(rule.message, isNot(contains('\n')));
      expect(rule.howToFix, isNot(contains('\n')));
      expect(rule.documentationAddress.pathSegments.last, rule.name);
    });
  });

  group('duplicate_test_assertion reports', () {
    test('an expect that repeats an earlier one of the block with only '
        'reading assertions between, with the message and the how-to-fix '
        'text of the rule', () async {
      const source = '''
class Counter {
  int value = 0;
  final List<int> items = [];
}

void main() {
  test('counts', () {
    final counter = Counter();
    expect(counter.value, 0);
    expect(counter.items.length, equals(0));
    expect(counter.value, 0);
  });
}
''';
      final violations = await violationsIn(source);

      expect(violations, [reportedAt(source, 'expect(counter.value, 0);')]);
      expect(violations.single.message, rule.message);
      expect(violations.single.howToFix, rule.howToFix);
    });

    test('a repeat with a matcher of the framework, an index into a list, a '
        'reason and a constant matcher', () async {
      const source = '''
void main() {
  test('reads', () {
    final values = [1, 2];
    expect(values, hasLength(2), reason: 'two');
    expect(values, hasLength(2), reason: 'two');
    expect(values[0] == 1, isTrue);
    expect(values[0] == 1, isTrue);
  });
}
''';

      expect(await violationsIn(source), [
        reportedAt(source, "expect(values, hasLength(2), reason: 'two');"),
        reportedAt(source, 'expect(values[0] == 1, isTrue);'),
      ]);
    });

    test('and its fix deletes the repeat, but not where a comment stands '
        'before it', () async {
      expect(
        await fixed('''
void main() {
  test('reads', () {
    const total = 3;
    expect(total, 3);
    expect(total, 3);
  });
  test('kept', () {
    const total = 3;
    expect(total, 3);
    // Checked again on purpose.
    expect(total, 3);
  });
}
'''),
        '''
void main() {
  test('reads', () {
    const total = 3;
    expect(total, 3);
  });
  test('kept', () {
    const total = 3;
    expect(total, 3);
    // Checked again on purpose.
    expect(total, 3);
  });
}
''',
      );
    });
  });

  group('duplicate_test_assertion does not report', () {
    test('a repeat after a statement that is no assertion, which can change '
        'what it reads', () async {
      final violations = await violationsIn('''
class Counter {
  int value = 0;
  void increment() => value++;
  void decrement() => value--;
}

void main() {
  test('counts', () {
    final counter = Counter();
    expect(counter.value, 0);
    counter.increment();
    counter.decrement();
    expect(counter.value, 0);
  });
}
''');

      expect(violations, isEmpty);
    });

    test('a repeat that a call or a getter of the source reads, or with a '
        'call between, which can give another value', () async {
      final violations = await violationsIn('''
class Reader {
  int _next = 0;
  int get next => _next++;
  bool moveNext() => ++_next < 3;
}

void main() {
  test('reads', () {
    final reader = Reader();
    expect(reader.moveNext(), isTrue);
    expect(reader.moveNext(), isTrue);
    expect(reader.next, 0);
    expect(reader.next, 0);
    expect(reader._next, 2);
    expect(reader.moveNext(), isTrue);
    expect(reader._next, 2);
  });
}
''');

      expect(violations, isEmpty);
    });

    test('matchers that run code or wait, an expectLater, and two '
        'assertions in different blocks', () async {
      final violations = await violationsIn('''
void main(List<String> arguments) {
  test('throws', () async {
    void fail() => throw StateError('x');
    expect(fail, throwsStateError);
    expect(fail, throwsStateError);
    expect(fail, throwsA(isTrue));
    expect(fail, throwsA(isTrue));
    final stream = Stream.value(1);
    expect(stream, emits(1));
    expect(stream, emits(1));
    await expectLater(stream, emits(1));
    await expectLater(stream, emits(1));
    if (arguments.isEmpty) {
      expect(arguments.length, 0);
    }
    expect(arguments.length, 0);
  });
}
''');

      expect(violations, isEmpty);
    });

    test('a method named expect, and an expect of code outside the test '
        'side', () async {
      final violations = await violationsIn('''
class Checker {
  void expect(Object? actual, Object? matcher) {}
}

void main() {
  test('checks', () {
    final checker = Checker();
    checker.expect(1, 1);
    checker.expect(1, 1);
  });
}
''');

      expect(violations, isEmpty);
      expect(
        await violationsOf(rule, '''
void expect(Object? actual, Object? matcher) {}

void main() {
  expect(1, 1);
  expect(1, 1);
}
'''),
        isEmpty,
      );
    });
  });
}
