import 'package:assay/assay.dart';
import 'package:test/test.dart';

import '../support/rule_harness.dart';
import '../support/text_places.dart';

/// The declarations the sources of the tests sort.
const _items = '''
class Item {
  Item(this.price, this.count, this.weight);

  final double price;

  final int count;

  final num weight;
}
''';

void main() {
  const rule = TruncatingComparator();

  /// Asserts that the rule reports [source], followed by the declarations
  /// of [_items], exactly at [texts], each the first appearance of its
  /// text.
  Future<void> expectReported(String source, List<String> texts) async {
    final whole = '$source\n$_items';
    expect(await violationsOf(rule, whole), [
      for (final text in texts)
        isViolationOf(rule.name, rangeOfText(whole, text)),
    ]);
  }

  group('truncating_comparator declares', () {
    test('that it is a blocking Dart rule whose lowest preset is '
        'recommended, with a fix and without rule parameters of its own', () {
      expect(rule.name, 'truncating_comparator');
      expect(rule.tier, Tier.blocking);
      expect(rule.scope, RuleScope.dart);
      expect(rule.lowestPreset, Preset.recommended);
      expect(rule.fix.description, "Compare with 'compareTo'");
      expect(rule.parameterSchema.own, isEmpty);
    });

    test('a message and a how-to-fix text of one line each, and the address '
        'of its documentation page', () {
      expect(rule.message, isNot(contains('\n')));
      expect(rule.howToFix, isNot(contains('\n')));
      expect(rule.documentationAddress.pathSegments.last, rule.name);
    });
  });

  group('truncating_comparator reports', () {
    test('a comparator given to sort that returns a difference of doubles '
        'cut by toInt, at the returned value, with the message and the '
        'how-to-fix text of the rule', () async {
      const source =
          '''
$_items
void order(List<Item> items) {
  items.sort((a, b) => (a.price - b.price).toInt());
}
''';
      final violations = await violationsOf(rule, source);

      expect(violations, [
        isViolationOf(
          rule.name,
          rangeOfText(source, '(a.price - b.price).toInt()'),
        ),
      ]);
      expect(violations.single.message, rule.message);
      expect(violations.single.howToFix, rule.howToFix);
    });

    test('round, floor, ceil and truncate, in a block body, of a num and of '
        'an int with a double, and a branch of a conditional', () async {
      await expectReported(
        '''
void order(List<Item> items) {
  items.sort((a, b) {
    return (b.price - a.price).round();
  });
  items.sort((a, b) => (a.weight - b.weight).floor());
  items.sort((a, b) => (a.count - b.price).ceil());
  items.sort(
    (a, b) => a.count == b.count ? (a.price - b.price).truncate() : 0,
  );
}
''',
        [
          '(b.price - a.price).round()',
          '(a.weight - b.weight).floor()',
          '(a.count - b.price).ceil()',
          '(a.price - b.price).truncate()',
        ],
      );
    });

    test('a comparator of a SplayTreeMap and a SplayTreeSet, of a parameter '
        'of a comparator type given by name, of a variable written as a '
        'Comparator and of one assigned', () async {
      await expectReported(
        '''
import 'dart:collection';

void sortBy(List<Item> items, {required int Function(Item, Item) compare}) {
  items.sort(compare);
}

Comparator<Item>? kept;

void order(List<Item> items) {
  SplayTreeMap<Item, int>((a, b) => (a.price - b.price).round());
  SplayTreeSet<Item>((a, b) => (a.weight - b.weight).round());
  sortBy(items, compare: (a, b) => (a.price - b.weight).round());
  final Comparator<Item> byPrice = (a, b) => (b.price - a.price).toInt();
  kept = (a, b) => (a.weight - b.price).floor();
  items.sort(byPrice);
}
''',
        [
          '(a.price - b.price).round()',
          '(a.weight - b.weight).round()',
          '(a.price - b.weight).round()',
          '(b.price - a.price).toInt()',
          '(a.weight - b.price).floor()',
        ],
      );
    });

    test('a compareTo method, and a function and a method torn off where a '
        'comparator is taken', () async {
      await expectReported(
        '''
class Weight implements Comparable<Weight> {
  Weight(this.grams);

  final double grams;

  @override
  int compareTo(Weight other) => (grams - other.grams).toInt();
}

int byPrice(Item a, Item b) {
  return (a.price - b.price).ceil();
}

abstract final class Orders {
  static int byWeight(Item a, Item b) => (a.weight - b.weight).round();
}

void order(List<Item> items) {
  items.sort(byPrice);
  items.sort((Orders.byWeight));
}
''',
        [
          '(grams - other.grams).toInt()',
          '(a.price - b.price).ceil()',
          '(a.weight - b.weight).round()',
        ],
      );
    });
  });

  group('truncating_comparator does not report', () {
    test('a difference of two ints, the sign of a difference, a comparison '
        'and a value that is not returned', () async {
      await expectReported('''
void order(List<Item> items) {
  items.sort((a, b) => (a.count - b.count).toInt());
  items.sort((a, b) => (a.price - b.price).sign.toInt());
  items.sort((a, b) => a.price.compareTo(b.price));
  items.sort((a, b) {
    final gap = (a.price - b.price).round();
    return gap == 0 ? a.count - b.count : gap;
  });
}
''', []);
    });

    test('a function that is no comparator: one not torn off, one of one '
        'parameter, one of parameters of two types, a variable without a '
        'written type and a function inside a comparator', () async {
      await expectReported('''
int gap(double a, double b) => (a - b).round();

void order(List<Item> items, double start) {
  print(items.map((item) => (item.price - start).round()));
  print(items.fold<int>(0, (sum, item) => (sum - item.price).round()));
  final cut = (double a, double b) => (a - b).round();
  print(cut);
  items.sort((a, b) {
    int steps(double from) {
      return (from - start).round();
    }

    return steps(a.price) - steps(b.price);
  });
}
''', []);
    });

    test('the callback of reduce, of fold and of any parameter declared to '
        'take a function that returns a type parameter, whatever the type '
        'argument of the call', () async {
      await expectReported('''
class Merger<T> {
  Merger(this.merge);

  final T Function(T, T) merge;
}

void total(List<int> counts) {
  print(counts.reduce((a, b) => (a - b * 0.5).round()));
  print(counts.fold<int>(0, (sum, count) => (sum - count / 2).round()));
  print(Merger<int>((a, b) => (a - b * 1.5).toInt()));
}
''', []);
    });
  });

  group("the fix of truncating_comparator in assay's engine", () {
    test('compares the two numbers, the first in brackets where it binds '
        'less tightly than a member access, the second without its '
        'own', () async {
      expect(
        await fixedSource(rule, '''
$_items
void order(List<Item> items) {
  items.sort((a, b) => (a.price - b.price).toInt());
  items.sort((a, b) => (b.price * 2 - a.price).round());
  items.sort((a, b) => (-a.price - (b.price + 1)).floor());
}
'''),
        '''
$_items
void order(List<Item> items) {
  items.sort((a, b) => a.price.compareTo(b.price));
  items.sort((a, b) => (b.price * 2).compareTo(a.price));
  items.sort((a, b) => (-a.price).compareTo(b.price + 1));
}
''',
      );
    });

    test('is not offered where a comment stands in the difference', () async {
      const source =
          '''
$_items
void order(List<Item> items) {
  items.sort((a, b) => (a.price /* net */ - b.price).toInt());
}
''';
      expect(await fixedSource(rule, source), source);
    });

    test('changes nothing outside a comparator, in the callbacks of reduce '
        'and fold', () async {
      const source = '''
int total(List<int> counts) {
  final halved = counts.fold<int>(0, (sum, count) => (sum - count / 2).round());
  return counts.reduce((a, b) => (a - b * 0.5).round()) + halved;
}
''';
      expect(await fixedSource(rule, source), source);
    });
  });

  group("truncating_comparator, in assay's engine,", () {
    test('is silenced by a suppression that names it by its name alone, '
        'with its justification', () async {
      const source =
          '''
$_items
void order(List<Item> items) {
  // Prices differ by whole units here.
  // ignore: truncating_comparator
  items.sort((a, b) => (a.price - b.price).toInt());
  items.sort((a, b) => (a.price - b.price).toInt());
}
''';
      expect(await violationsOf(rule, source), [
        isViolationOf(
          rule.name,
          rangeOfText(source, '(a.price - b.price).toInt()', occurrence: 1),
        ),
      ]);
    });
  });
}
