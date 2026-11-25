import 'package:assay/assay.dart';
import 'package:assay_cli/assay_cli.dart';
import 'package:test/test.dart';

import '../support/rule_harness.dart';
import '../support/text_places.dart';

/// The two shapes of `no_trivial_assertion` beside a value compared with
/// itself and a literal asserted: `isNotNull` on a value whose type cannot
/// hold null, and an `assert` of literals only.
void main() {
  const rule = NoTrivialAssertion();

  /// A minimal stand-in for the functions and matchers of a test package. It
  /// is added after the source of each test, so the lines of the source keep
  /// their numbers.
  const testApi = '''

void expect(Object? actual, Object? matcher, {String? reason}) {}
const Object isNotNull = 'isNotNull';
''';

  /// The violations of the rule in [source], a file that has the stand-in
  /// for the test package below it.
  Future<List<ResultViolation>> violationsIn(String source) => violationsOf(
    rule,
    '$source$testApi',
    placed: const Placed(path: 'test/source_test.dart'),
  );

  /// A violation that covers [text] in [source].
  Matcher reportedAt(String source, String text) =>
      isViolationOf('no_trivial_assertion', rangeOfText(source, text));

  group('no_trivial_assertion declares', () {
    test('a message and a how-to-fix text of one line each for each of the '
        'two shapes', () {
      for (final text in [
        NoTrivialAssertion.notNullableMessage,
        NoTrivialAssertion.notNullableHowToFix,
        NoTrivialAssertion.literalConditionMessage,
        NoTrivialAssertion.literalConditionHowToFix,
      ]) {
        expect(text, isNot(contains('\n')));
      }
    });
  });

  group('no_trivial_assertion reports', () {
    test('an expect of isNotNull on a value whose type cannot hold null, '
        'with the message and the how-to-fix text of the shape', () async {
      const source = '''
class Cart {
  int total = 0;
  List<int> items = [];
}

void check(Cart cart, Future<int> loading) {
  expect(cart.total, isNotNull);
  expect(cart.items, isNotNull, reason: 'made');
  expect(loading, isNotNull);
}
''';
      final violations = await violationsIn(source);

      expect(violations, [
        reportedAt(source, 'expect(cart.total, isNotNull)'),
        reportedAt(source, "expect(cart.items, isNotNull, reason: 'made')"),
        reportedAt(source, 'expect(loading, isNotNull)'),
      ]);
      expect(violations.first.message, NoTrivialAssertion.notNullableMessage);
      expect(violations.first.howToFix, NoTrivialAssertion.notNullableHowToFix);
    });

    test('an assert whose condition is made of literals and folds to true, '
        'with the message and the how-to-fix text of the shape', () async {
      const source = '''
void check() {
  assert(2 > 1);
  assert(!false && 1 <= 1);
  assert('a' != 'b', 'differ');
  assert(-1 < 0);
}
''';
      final violations = await violationsIn(source);

      expect(violations, [
        reportedAt(source, 'assert(2 > 1)'),
        reportedAt(source, 'assert(!false && 1 <= 1)'),
        reportedAt(source, "assert('a' != 'b', 'differ')"),
        reportedAt(source, 'assert(-1 < 0)'),
      ]);
      expect(
        violations.first.message,
        NoTrivialAssertion.literalConditionMessage,
      );
      expect(
        violations.first.howToFix,
        NoTrivialAssertion.literalConditionHowToFix,
      );
    });
  });

  group('no_trivial_assertion does not report', () {
    test('isNotNull on a value whose type can hold null, of dynamic, of '
        'Object? or of a type parameter that may be nullable', () async {
      final violations = await violationsIn('''
void check<T>(int? count, dynamic raw, Object? value, T item) {
  expect(count, isNotNull);
  expect(raw, isNotNull);
  expect(value, isNotNull);
  expect(item, isNotNull);
}
''');

      expect(violations, isEmpty);
    });

    test('an assert of literals that never holds, as assert(false) marks a '
        'place not to reach, and an assert that reads a name, even of a '
        'constant', () async {
      final violations = await violationsIn('''
const maxItems = 3;

void check(int count) {
  assert(false);
  assert(1 > 2);
  assert(maxItems > 0);
  assert(count > 0 || 1 > 2);
}
''');

      expect(violations, isEmpty);
    });
  });
}
