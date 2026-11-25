import 'package:assay/assay.dart';
import 'package:assay_cli/assay_cli.dart';
import 'package:test/test.dart';

import '../support/rule_harness.dart';

void main() {
  const rule = NoTrivialAssertion();

  /// A minimal stand-in for the functions and matchers of a test package. It
  /// is added after the source of each test, so the lines of the source keep
  /// their numbers.
  const testApi = '''

void test(String description, Object? Function() body) {}
void expect(Object? actual, Object? matcher, {String? reason}) {}
void expectLater(Object? actual, Object? matcher) {}
Object equals(Object? expected) => Object();
const Object isTrue = 'isTrue';
const Object isFalse = 'isFalse';
const Object isNull = 'isNull';
const Object isNotNull = 'isNotNull';
''';

  /// The violations of the rule in [source], a file that has the stand-in
  /// for the test package below it.
  Future<List<ResultViolation>> violationsIn(String source) => violationsOf(
    rule,
    '$source$testApi',
    placed: const Placed(path: 'test/source_test.dart'),
  );

  /// A violation that covers [text], which starts at [line]:[column] and
  /// stays on that line.
  Matcher reportedAt(int line, int column, String text) => isViolationOf(
    'no_trivial_assertion',
    ViolationRange(
      startLine: line,
      startColumn: column,
      endLine: line,
      endColumn: column + text.length,
    ),
  );

  group('no_trivial_assertion declares', () {
    test('that it is a blocking Dart rule', () {
      expect(rule.name, 'no_trivial_assertion');
      expect(rule.tier, Tier.blocking);
      expect(rule.scope, RuleScope.dart);
    });

    test('no rule parameters beyond the common two', () {
      expect(rule.parameterSchema.own, isEmpty);
      expect(
        rule.parameterSchema.parameters.map((parameter) => parameter.name),
        ['enabled', 'exclude'],
      );
    });

    test('a message and a how-to-fix text of one line each', () {
      expect(rule.message, isNotEmpty);
      expect(rule.message, isNot(contains('\n')));
      expect(rule.howToFix, isNotEmpty);
      expect(rule.howToFix, isNot(contains('\n')));
    });

    test('the address of its documentation page', () {
      expect(
        rule.documentationAddress.pathSegments.last,
        'no_trivial_assertion',
      );
    });
  });

  group('no_trivial_assertion reports', () {
    test('an expect of the literal true against isTrue, at the call, with '
        'the message and the how-to-fix text of the rule', () async {
      final violations = await violationsIn('''
void main() {
  test('works', () {
    expect(true, isTrue);
  });
}
''');

      expect(violations, [reportedAt(3, 5, 'expect(true, isTrue)')]);
      expect(violations.single.message, rule.message);
      expect(violations.single.howToFix, rule.howToFix);
    });

    test('an expect of a literal against itself, through equals and in '
        'expectLater too', () async {
      final violations = await violationsIn('''
void check() {
  expect(1, 1);
  expect('done', 'done');
  expect(2.5, equals(2.5));
  expect(null, null);
  expect(-1, -1);
  expectLater(false, false);
}
''');

      expect(violations, [
        reportedAt(2, 3, 'expect(1, 1)'),
        reportedAt(3, 3, "expect('done', 'done')"),
        reportedAt(4, 3, 'expect(2.5, equals(2.5))'),
        reportedAt(5, 3, 'expect(null, null)'),
        reportedAt(6, 3, 'expect(-1, -1)'),
        reportedAt(7, 3, 'expectLater(false, false)'),
      ]);
    });

    test('an expect of a literal against the matcher of that literal, '
        'whatever its reason', () async {
      final violations = await violationsIn('''
void check() {
  expect(false, isFalse);
  expect(null, isNull);
  expect(0, isNotNull);
  expect('done', isNotNull);
  expect((true), isTrue, reason: 'It is true.');
}
''');

      expect(violations, [
        reportedAt(2, 3, 'expect(false, isFalse)'),
        reportedAt(3, 3, 'expect(null, isNull)'),
        reportedAt(4, 3, 'expect(0, isNotNull)'),
        reportedAt(5, 3, "expect('done', isNotNull)"),
        reportedAt(6, 3, "expect((true), isTrue, reason: 'It is true.')"),
      ]);
    });

    test('an expect of a value against itself: a name or a chain of '
        'names', () async {
      final violations = await violationsIn('''
class Cart {
  int get total => 0;

  Cart get parent => this;

  void check(int sum, Cart other) {
    expect(sum, sum);
    expect(other.total, other.total);
    expect(other.parent.total, equals(other.parent.total));
    expect(this.total, (this.total));
    expect(other . total, other.total);
  }
}
''');

      expect(violations, [
        reportedAt(7, 5, 'expect(sum, sum)'),
        reportedAt(8, 5, 'expect(other.total, other.total)'),
        reportedAt(
          9,
          5,
          'expect(other.parent.total, equals(other.parent.total))',
        ),
        reportedAt(10, 5, 'expect(this.total, (this.total))'),
        reportedAt(11, 5, 'expect(other . total, other.total)'),
      ]);
    });

    test('an expect that a comparison of an operand with itself is '
        'true', () async {
      final violations = await violationsIn('''
void check(int sum) {
  expect(sum == sum, isTrue);
  expect(1 == 1, true);
  expect(true, equals(true));
}
''');

      expect(violations, [
        reportedAt(2, 3, 'expect(sum == sum, isTrue)'),
        reportedAt(3, 3, 'expect(1 == 1, true)'),
        reportedAt(4, 3, 'expect(true, equals(true))'),
      ]);
    });

    test('an assert of the literal true, or of an operand against itself, '
        'as a statement and in the initializers of a constructor', () async {
      final violations = await violationsIn('''
class Size {
  Size(this.width) : assert(true);

  final int width;

  void check() {
    assert(true);
    assert((true), 'It is true.');
    assert(width == width);
    assert(1 == 1);
  }
}
''');

      expect(violations, [
        reportedAt(2, 22, 'assert(true)'),
        reportedAt(7, 5, 'assert(true)'),
        reportedAt(8, 5, "assert((true), 'It is true.')"),
        reportedAt(9, 5, 'assert(width == width)'),
        reportedAt(10, 5, 'assert(1 == 1)'),
      ]);
    });

    test('a value compared with itself also where its class declares an == '
        'of its own, which such an assertion would test', () async {
      final violations = await violationsIn('''
void main() {
  test('equality is reflexive', () {
    const money = Money(5);
    expect(money == money, isTrue);
    expect(money, equals(money));
    expect(money, money);
    expect(money.hashCode, money.hashCode);
  });
}

class Money {
  const Money(this.cents);

  final int cents;

  @override
  bool operator ==(Object other) => other is Money && other.cents == cents;

  @override
  int get hashCode => cents;
}
''');

      expect(violations, [
        reportedAt(4, 5, 'expect(money == money, isTrue)'),
        reportedAt(5, 5, 'expect(money, equals(money))'),
        reportedAt(6, 5, 'expect(money, money)'),
        reportedAt(7, 5, 'expect(money.hashCode, money.hashCode)'),
      ]);
    });
  });

  group('no_trivial_assertion does not report', () {
    test('an assertion whose two sides differ in a token', () async {
      final violations = await violationsIn('''
class Cart {
  int get total => 0;
}

void check(int sum, int count, Cart cart, Cart other) {
  expect(sum, count);
  expect(1, 2);
  expect(sum, 1);
  expect(cart.total, other.total);
  expect('done', "done");
  expect(1, 1.0);
  assert(sum == count);
  assert(sum > 0);
}
''');

      expect(violations, isEmpty);
    });

    test('a value against a matcher, a literal against a matcher it does '
        'not satisfy, or an assert of a value or of false', () async {
      final violations = await violationsIn('''
void check(bool ready, Object? value) {
  expect(ready, isTrue);
  expect(ready, true);
  expect(value, isNull);
  expect(value, isNotNull);
  expect(true, isFalse);
  expect(false, isTrue);
  expect(null, isNotNull);
  expect(0, isNull);
  assert(ready);
  assert(false);
}
''');

      expect(violations, isEmpty);
    });

    test('a call, a creation, an index or a collection against itself, '
        'which can test the code that makes the value', () async {
      final violations = await violationsIn('''
class Cart {
  const Cart();

  int sum() => 0;

  int operator [](int index) => index;
}

void check(Cart cart) {
  expect(cart.sum(), cart.sum());
  expect(Cart(), Cart());
  expect(const Cart(), const Cart());
  expect(cart[0], cart[0]);
  expect([1, 2], [1, 2]);
  expect(cart.sum() == cart.sum(), isTrue);
  assert(cart.sum() == cart.sum());
}
''');

      expect(violations, isEmpty);
    });

    test('an expression that is always true in another way, but for an '
        'assert of literals only', () async {
      final violations = await violationsIn('''
void check(int sum) {
  expect(1 + 1, 2);
  expect(!false, isTrue);
  expect(sum != sum, isFalse);
  expect(sum >= sum, isTrue);
  assert(sum <= sum);
}
''');

      expect(violations, isEmpty);
    });

    test('a call of another name, and a method named expect on an '
        'object', () async {
      final violations = await violationsIn('''
class Robot {
  void expect(Object? actual, Object? matcher) {}
}

void compare(Object? actual, Object? matcher) {}

void check(Robot robot) {
  compare(true, true);
  robot.expect(true, true);
}
''');

      expect(violations, isEmpty);
    });
  });

  group("no_trivial_assertion, in assay's engine,", () {
    test('is silenced by a justified suppression directly above the line of '
        'the assertion', () async {
      final violations = await violationsIn('''
void check() {
  // This file shows the test runner a passing test; nothing is under test.
  // ignore: assay/no_trivial_assertion
  expect(true, isTrue);
  expect(1, 1);
}
''');

      expect(violations, [reportedAt(5, 3, 'expect(1, 1)')]);
    });
  });
}
