import 'package:test/test.dart';

import '../support/parsed_source.dart';

void main() {
  group('the functions of a compilation unit are', () {
    test('a top-level function, a method, a getter, a setter and an '
        'operator, each named by its name', () {
      final parsed = ParsedSource('''
int total(List<int> prices) => 0;

int get count => 0;

set count(int value) {}

class Money {
  int get cents => 0;

  set cents(int value) {}

  Money plus(Money other) => other;

  Money operator +(Money other) => other;

  static Money parse(String text) => Money();
}
''');

      expect(parsed.names, [
        'total',
        'count',
        'count',
        'cents',
        'cents',
        'plus',
        '+',
        'parse',
      ]);
    });

    test('a constructor that has a body, named by the name of its class '
        'and its own name', () {
      final parsed = ParsedSource('''
class Cart {
  Cart(this.items) {
    items.sort();
  }

  Cart.empty() : items = [] {}

  factory Cart.of(List<int> items) {
    return Cart(items);
  }

  final List<int> items;
}
''');

      expect(parsed.names, ['Cart', 'Cart.empty', 'Cart.of']);
    });

    test('a local function, named by its name, and a closure, named by its '
        'parameter list', () {
      final parsed = ParsedSource('''
int total(List<int> prices) {
  int doubled(int price) => price * 2;
  return prices.map((price) => doubled(price)).fold(0, (sum, price) {
    return sum + price;
  });
}

final compare = (int a, int b) => a - b;
''');

      expect(parsed.names, [
        'total',
        'doubled',
        '(price)',
        '(sum, price)',
        '(int a, int b)',
      ]);
    });

    test('a function before the functions declared inside it', () {
      final parsed = ParsedSource('''
void outer() {
  void inner() {
    final innermost = () {};
  }
}

void next() {}
''');

      expect(parsed.names, ['outer', 'inner', '()', 'next']);
    });

    test('a declaration with no body: an abstract method and an external '
        'function', () {
      final parsed = ParsedSource('''
external int now();

abstract class Shape {
  double area();
}
''');

      expect(parsed.names, ['now', 'area']);
    });

    test('a method of a mixin, an extension, an extension type and an '
        'enum', () {
      final parsed = ParsedSource('''
mixin Named {
  String describe() => '';
}

extension Doubling on int {
  int twice() => this * 2;
}

extension type Id(int value) {
  Id next() => Id(value + 1);
}

enum Level {
  low,
  high;

  bool atLeast(Level other) => index >= other.index;
}
''');

      expect(parsed.names, ['describe', 'twice', 'next', 'atLeast']);
    });
  });

  group('the functions of a compilation unit are not', () {
    test('a constructor with no body, with or without initializers', () {
      final parsed = ParsedSource('''
class Point {
  const Point(this.x, this.y);

  Point.origin() : x = 0, y = 0;

  factory Point.same(int x, int y) = Point;

  final int x;
  final int y;
}
''');

      expect(parsed.names, isEmpty);
    });

    test('a function type: a type alias, the type of a parameter or of a '
        'variable', () {
      final parsed = ParsedSource('''
typedef Compare = int Function(int a, int b);

int Function(int)? transform;

void sort(List<int> items, int compare(int a, int b)) {}
''');

      expect(parsed.names, ['sort']);
    });
  });
}
