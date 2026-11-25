import 'package:assay/assay.dart';
import 'package:test/test.dart';

import '../support/analyzer_host.dart';

/// The analyzer-host tests of `no_trivial_assertion`. They state the same
/// places as the own-harness tests in `no_trivial_assertion_test.dart`; the
/// two files are kept in step.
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

  /// The range of [text], which starts at [line]:[column] and stays on that
  /// line.
  ViolationRange at(int line, int column, String text) => ViolationRange(
    startLine: line,
    startColumn: column,
    endLine: line,
    endColumn: column + text.length,
  );

  /// Asserts that the rule reports [source], a file that has the stand-in
  /// for the test package below it, at exactly [places].
  Future<void> expectViolations(String source, List<ViolationRange> places) =>
      inAnalyzerHost(
        rule,
        (host) => host.assertViolations('$source$testApi', places),
      );

  group('no_trivial_assertion reports in the analyzer host', () {
    test('an expect of the literal true against isTrue, at the call, with '
        'the message and the how-to-fix text of the rule', () async {
      await inAnalyzerHost(rule, (host) async {
        await host.assertViolations(
          '''
void main() {
  test('works', () {
    expect(true, isTrue);
  });
}
$testApi''',
          [at(3, 5, 'expect(true, isTrue)')],
        );

        final diagnostic = host.violationsAmong(host.result.diagnostics).single;
        expect(diagnostic.message, rule.message);
        expect(diagnostic.correctionMessage, rule.howToFix);
      });
    });

    test('an expect of a literal against itself, through equals and in '
        'expectLater too', () async {
      await expectViolations(
        '''
void check() {
  expect(1, 1);
  expect('done', 'done');
  expect(2.5, equals(2.5));
  expect(null, null);
  expect(-1, -1);
  expectLater(false, false);
}
''',
        [
          at(2, 3, 'expect(1, 1)'),
          at(3, 3, "expect('done', 'done')"),
          at(4, 3, 'expect(2.5, equals(2.5))'),
          at(5, 3, 'expect(null, null)'),
          at(6, 3, 'expect(-1, -1)'),
          at(7, 3, 'expectLater(false, false)'),
        ],
      );
    });

    test('an expect of a literal against the matcher of that literal, '
        'whatever its reason', () async {
      await expectViolations(
        '''
void check() {
  expect(false, isFalse);
  expect(null, isNull);
  expect(0, isNotNull);
  expect('done', isNotNull);
  expect((true), isTrue, reason: 'It is true.');
}
''',
        [
          at(2, 3, 'expect(false, isFalse)'),
          at(3, 3, 'expect(null, isNull)'),
          at(4, 3, 'expect(0, isNotNull)'),
          at(5, 3, "expect('done', isNotNull)"),
          at(6, 3, "expect((true), isTrue, reason: 'It is true.')"),
        ],
      );
    });

    test('an expect of a value against itself: a name or a chain of '
        'names', () async {
      await expectViolations(
        '''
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
''',
        [
          at(7, 5, 'expect(sum, sum)'),
          at(8, 5, 'expect(other.total, other.total)'),
          at(9, 5, 'expect(other.parent.total, equals(other.parent.total))'),
          at(10, 5, 'expect(this.total, (this.total))'),
          at(11, 5, 'expect(other . total, other.total)'),
        ],
      );
    });

    test('an expect that a comparison of an operand with itself is '
        'true', () async {
      await expectViolations(
        '''
void check(int sum) {
  expect(sum == sum, isTrue);
  expect(1 == 1, true);
  expect(true, equals(true));
}
''',
        [
          at(2, 3, 'expect(sum == sum, isTrue)'),
          at(3, 3, 'expect(1 == 1, true)'),
          at(4, 3, 'expect(true, equals(true))'),
        ],
      );
    });

    test('an assert of the literal true, or of an operand against itself, '
        'as a statement and in the initializers of a constructor', () async {
      await expectViolations(
        '''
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
''',
        [
          at(2, 22, 'assert(true)'),
          at(7, 5, 'assert(true)'),
          at(8, 5, "assert((true), 'It is true.')"),
          at(9, 5, 'assert(width == width)'),
          at(10, 5, 'assert(1 == 1)'),
        ],
      );
    });

    test('a value compared with itself also where its class declares an == '
        'of its own, which such an assertion would test', () async {
      await expectViolations(
        '''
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
''',
        [
          at(4, 5, 'expect(money == money, isTrue)'),
          at(5, 5, 'expect(money, equals(money))'),
          at(6, 5, 'expect(money, money)'),
          at(7, 5, 'expect(money.hashCode, money.hashCode)'),
        ],
      );
    });
  });

  group('no_trivial_assertion does not report in the analyzer host', () {
    test('an assertion whose two sides differ in a token', () async {
      await expectViolations('''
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
''', const []);
    });

    test('a value against a matcher, a literal against a matcher it does '
        'not satisfy, or an assert of a value or of false', () async {
      await expectViolations('''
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
''', const []);
    });

    test('a call, a creation, an index or a collection against itself, '
        'which can test the code that makes the value', () async {
      await expectViolations('''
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
''', const []);
    });

    test('an expression that is always true in another way, but for an '
        'assert of literals only, which has a message of its own', () async {
      await inAnalyzerHost(rule, (host) async {
        await host.assertViolations(
          '''
void check(int sum) {
  expect(1 + 1, 2);
  expect(!false, isTrue);
  expect(sum != sum, isFalse);
  expect(sum >= sum, isTrue);
  assert(!false);
  assert(sum <= sum);
}
$testApi''',
          [
            const ViolationRange(
              startLine: 6,
              startColumn: 3,
              endLine: 6,
              endColumn: 17,
            ),
          ],
        );
        expect(
          host.violationsAmong(host.result.diagnostics).single.message,
          NoTrivialAssertion.literalConditionMessage,
        );
      });
    });

    test('a call of another name, and a method named expect on an '
        'object', () async {
      await expectViolations('''
class Robot {
  void expect(Object? actual, Object? matcher) {}
}

void compare(Object? actual, Object? matcher) {}

void check(Robot robot) {
  compare(true, true);
  robot.expect(true, true);
}
''', const []);
    });
  });
}
