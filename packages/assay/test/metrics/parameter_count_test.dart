import 'package:assay/assay.dart';
import 'package:test/test.dart';

import '../support/parsed_source.dart';

void main() {
  /// The parameter count of the function of [source] that is named with
  /// [name].
  int countOf(String source, [String name = 'f']) =>
      parameterCountOf(ParsedSource(source).function(name));

  group('the parameter count of a function counts', () {
    test('each positional parameter', () {
      expect(countOf('void f(int a, int b, int c) {}\n'), 3);
    });

    test('each optional positional parameter', () {
      expect(countOf('void f(int a, [int b = 0, int? c]) {}\n'), 3);
    });

    test('each named parameter, required or not', () {
      expect(countOf('void f({required int a, int b = 0, int? c}) {}\n'), 3);
    });

    test('positional and named parameters together', () {
      expect(countOf('void f(int a, int b, {int? c, int? d}) {}\n'), 4);
    });

    test('a parameter that initializes a field or is passed on to the '
        'superclass', () {
      expect(
        countOf('''
class Base {
  Base(this.id);

  final int id;
}

class Item extends Base {
  Item(super.id, this.name, {required this.price}) {
    print(name);
  }

  final String name;
  final int price;
}
''', 'Item'),
        3,
      );
    });

    test('a parameter that is itself a function as one', () {
      expect(
        countOf('''
void f(int compare(int a, int b), void Function(int, int, int) report) {}
'''),
        2,
      );
    });

    test('the one parameter of a setter and of an operator', () {
      const source = '''
class Money {
  set cents(int value) {}

  Money operator +(Money other) => other;
}
''';

      expect(countOf(source, 'cents'), 1);
      expect(countOf(source, '+'), 1);
    });

    test('the parameters of a closure and of a local function as their '
        'own', () {
      const source = '''
void f(List<int> items) {
  int weighted(int item, int weight, int offset) => item * weight + offset;
  items.fold<int>(0, (sum, item) => sum + weighted(item, 2, 1));
}
''';

      expect(countOf(source), 1);
      expect(countOf(source, 'weighted'), 3);
      expect(countOf(source, '(sum, item)'), 2);
    });
  });

  group('the parameter count of a function is 0 for', () {
    test('a function with an empty parameter list', () {
      expect(countOf('void f() {}\n'), 0);
    });

    test('a getter, which has no parameter list', () {
      expect(countOf('int get f => 0;\n'), 0);
    });
  });

  test('the parameter count of a function does not count a type '
      'parameter', () {
    expect(countOf('T f<T, U>(T a, U b) => a;\n'), 2);
  });
}
