import 'package:assay/assay.dart';
import 'package:test/test.dart';

import '../support/rule_harness.dart';
import '../support/text_places.dart';

void main() {
  const rule = TypedefForPrimitive();

  /// Asserts that the rule reports [source] exactly at the names of
  /// [aliases], each declared as `typedef <alias>`.
  Future<void> expectReported(String source, List<String> aliases) async {
    expect(await violationsOf(rule, source), [
      for (final alias in aliases)
        isViolationOf(
          rule.name,
          rangeOfText(source, alias, inside: 'typedef $alias'),
        ),
    ]);
  }

  group('typedef_for_primitive declares', () {
    test('that it is an advisory Dart rule whose lowest preset is strict, '
        'without a fix and without rule parameters of its own', () {
      expect(rule.name, 'typedef_for_primitive');
      expect(rule.tier, Tier.advisory);
      expect(rule.scope, RuleScope.dart);
      expect(rule.lowestPreset, Preset.strict);
      expect(rule.fix, isNull);
      expect(rule.parameterSchema.own, isEmpty);
    });

    test('a message and a how-to-fix text of one line each, and the address '
        'of its documentation page', () {
      expect(rule.message, isNot(contains('\n')));
      expect(rule.howToFix, isNot(contains('\n')));
      expect(rule.documentationAddress.pathSegments.last, rule.name);
    });
  });

  group('typedef_for_primitive reports', () {
    test('an alias of an int, at its name, with a message and a how-to-fix '
        'text that name the alias and the type', () async {
      const source = '''
typedef OrderId = int;

OrderId next(OrderId id) => id + 1;
''';
      final violations = await violationsOf(rule, source);

      expect(violations, [
        isViolationOf(
          rule.name,
          rangeOfText(source, 'OrderId', inside: 'typedef OrderId'),
        ),
      ]);
      expect(
        violations.single.message,
        "'OrderId' is another name for 'int' and no type of its own, so any "
        "'int' is taken where 'OrderId' is asked.",
      );
      expect(
        violations.single.howToFix,
        "Make 'OrderId' an extension type, such as 'extension type const "
        "OrderId(int value) {}'.",
      );
    });

    test('an alias of a double, a num, a String and a bool, a nullable one, '
        'a private one, one with a type parameter, and an alias of such an '
        'alias', () async {
      const source = '''
typedef Price = double;
typedef Amount = num;
typedef Email = String;
typedef Flag = bool;
typedef MaybeId = int?;
typedef _Code = String;
typedef Tagged<T> = String;
typedef CustomerEmail = Email;

_Code code(Tagged<int> tag) => tag;
''';
      final violations = await violationsOf(rule, source);

      expect(violations, [
        for (final alias in [
          'Price',
          'Amount',
          'Email',
          'Flag',
          'MaybeId',
          '_Code',
          'Tagged',
          'CustomerEmail',
        ])
          isViolationOf(
            rule.name,
            rangeOfText(source, alias, inside: 'typedef $alias'),
          ),
      ]);
      expect(
        violations[4].howToFix,
        "Make 'MaybeId' an extension type, such as 'extension type const "
        "MaybeId(int? value) {}'.",
      );
      expect(
        violations[6].howToFix,
        "Make 'Tagged' an extension type, such as 'extension type const "
        "Tagged<T>(String value) {}'.",
      );
    });
  });

  group('typedef_for_primitive does not report', () {
    test('an alias of a class, a collection, a record, a function type, '
        'Object or dynamic, an old-style alias of a function, and an '
        'extension type', () async {
      await expectReported('''
class Order {}

typedef Shop = Order;
typedef Ids = List<int>;
typedef Point = ({int x, int y});
typedef Parse = int Function(String text);
typedef Anything = Object;
typedef Json = dynamic;
typedef bool Check(int value);

extension type const OrderId(int value) {}
''', []);
    });
  });

  group("typedef_for_primitive, in assay's engine,", () {
    test('is silenced by a suppression that names it by its name alone, '
        'with its justification', () async {
      const source = '''
// The generated client names its identifiers this way.
// ignore: typedef_for_primitive
typedef OrderId = int;
typedef CustomerId = int;
''';
      await expectReported(source, ['CustomerId']);
    });
  });
}
