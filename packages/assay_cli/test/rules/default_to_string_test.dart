import 'package:assay/assay.dart';
import 'package:test/test.dart';

import '../support/rule_harness.dart';

void main() {
  const rule = DefaultToString();

  /// A violation that covers [text], which starts at [line]:[column] and
  /// stays on that line.
  Matcher reportedAt(int line, int column, String text) => isViolationOf(
    'default_to_string',
    ViolationRange(
      startLine: line,
      startColumn: column,
      endLine: line,
      endColumn: column + text.length,
    ),
  );

  group('default_to_string declares', () {
    test('that it is an advisory Dart rule whose lowest preset is '
        'recommended, without a fix and without rule parameters of its '
        'own', () {
      expect(rule.name, 'default_to_string');
      expect(rule.tier, Tier.advisory);
      expect(rule.scope, RuleScope.dart);
      expect(rule.lowestPreset, Preset.recommended);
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

  group('default_to_string reports', () {
    test('toString() of a class that declares none, with the message and '
        'the how-to-fix text of the rule', () async {
      final violations = await violationsOf(rule, '''
class Order {
  final int id = 1;
}

String shown(Order order) => order.toString();
''');

      expect(violations, [reportedAt(5, 30, 'order.toString()')]);
      expect(violations.single.message, rule.message);
      expect(violations.single.howToFix, rule.howToFix);
    });

    test(
      'toString() of a subclass and of a nullable value with ?., and an '
      'interpolation in a toString and in the text of a Text widget',
      () async {
        final violations = await violationsOf(rule, r'''
import 'package:flutter/widgets.dart';

class Item {}

class Special extends Item {}

class Cart {
  Cart(this.item);

  final Item item;

  @override
  String toString() => 'Cart($item)';
}

Widget label(Special special, Item? maybe) {
  print(special.toString());
  print(maybe?.toString());
  return Text('Item: ${maybe ?? special}');
}
''', placed: const Placed(usesFlutter: true));

        expect(violations, [
          reportedAt(13, 31, 'item'),
          reportedAt(17, 9, 'special.toString()'),
          reportedAt(18, 9, 'maybe?.toString()'),
          reportedAt(19, 24, 'maybe ?? special'),
        ]);
      },
    );
  });

  group('default_to_string does not report', () {
    test('a class with a toString of its own or of a class or a mixin above '
        'it, an enum, a record, a type parameter, Object, and an abstract '
        'or a sealed class', () async {
      final violations = await violationsOf(rule, '''
class Named {
  @override
  String toString() => 'Named';
}

class Child extends Named {}

mixin Shown {
  @override
  String toString() => 'Shown';
}

class Mixed with Shown {}

enum Stage { open }

abstract class Shape {}

sealed class Result {}

void run<T>(
  Named named,
  Child child,
  Mixed mixed,
  Stage stage,
  (int, int) pair,
  T value,
  Object object,
  Shape shape,
  Result result,
) {
  print(named.toString());
  print(child.toString());
  print(mixed.toString());
  print(stage.toString());
  print(pair.toString());
  print(value.toString());
  print(object.toString());
  print(shape.toString());
  print(result.toString());
}
''');

      expect(violations, isEmpty);
    });

    test('an interpolation outside a toString and a Text widget, also in a '
        'widget that extends Text, and toString() on this', () async {
      final violations = await violationsOf(rule, r'''
import 'package:flutter/widgets.dart';

class Item {
  String describe() => 'Item ${this.toString()}';
}

class Tagged extends Text {
  const Tagged(super.data, {super.key, this.tag});

  final Object? tag;
}

Widget label(Item item) {
  print('Item: $item');
  return Tagged('Item', tag: '$item');
}
''', placed: const Placed(usesFlutter: true));

      expect(violations, isEmpty);
    });
  });

  group("default_to_string, in assay's engine,", () {
    test('is silenced by a suppression that names it by its name alone, '
        'with its justification', () async {
      final violations = await violationsOf(rule, '''
class Order {}

void run(Order first, Order second) {
  // The kind of the object is all the log needs.
  // ignore: default_to_string
  print(first.toString());
  print(second.toString());
}
''');

      expect(violations, [reportedAt(7, 9, 'second.toString()')]);
    });
  });
}
