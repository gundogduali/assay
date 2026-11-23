import 'package:analyzer/dart/analysis/utilities.dart';
import 'package:assay/assay.dart';
import 'package:test/test.dart';

void main() {
  /// Every class of [source], in source order.
  List<ClassSyntax> classesIn(String source) =>
      classesOf(parseString(content: source).unit);

  /// The methods per class of the one class of [source].
  int countOf(String source) => methodsPerClassOf(classesIn(source).single);

  group('the classes of a compilation unit are', () {
    test('each class, mixin, extension, enum and extension type, in source '
        'order, with its kind and its name', () {
      final classes = classesIn('''
class Cart {}

mixin Priced {}

extension CartTotals on Cart {}

enum Size { small, large }

extension type Cents(int value) {}
''');

      expect(
        [for (final found in classes) (found.kind, found.name)],
        [
          (ClassKind.classDeclaration, 'Cart'),
          (ClassKind.mixinDeclaration, 'Priced'),
          (ClassKind.extensionDeclaration, 'CartTotals'),
          (ClassKind.enumDeclaration, 'Size'),
          (ClassKind.extensionTypeDeclaration, 'Cents'),
        ],
      );
    });

    test('an extension with no name, which has none, and is placed at its '
        'keyword', () {
      const source = 'extension on String {}\n';
      final found = classesIn(source).single;

      expect(found.name, isNull);
      expect(found.kind, ClassKind.extensionDeclaration);
      expect(
        source.substring(found.nameRange.offset, found.nameRange.end),
        'extension',
      );
    });

    test('placed at their names', () {
      const source = 'abstract class Cart {}\n';
      final found = classesIn(source).single;

      expect(
        source.substring(found.nameRange.offset, found.nameRange.end),
        'Cart',
      );
    });

    test('not a class alias, a type alias or a top-level function', () {
      expect(
        classesIn('''
mixin Priced {}

class Base {}

class Cart = Base with Priced;

typedef Prices = List<int>;

void main() {}
'''),
        hasLength(2),
      );
    });
  });

  group('the methods per class count', () {
    test('each method, instance and static, and each operator', () {
      expect(
        countOf('''
class Money {
  Money plus(Money other) => other;

  Money operator +(Money other) => other;

  static Money parse(String text) => Money();
}
'''),
        3,
      );
    });

    test('an abstract method, which is declared all the same', () {
      expect(
        countOf('''
abstract class Shape {
  double area();

  double perimeter();
}
'''),
        2,
      );
    });

    test('the methods of a mixin, an extension, an enum and an extension '
        'type', () {
      expect(countOf('mixin M {\n  void a() {}\n  void b() {}\n}\n'), 2);
      expect(
        countOf('extension E on int {\n  int twice() => this * 2;\n}\n'),
        1,
      );
      expect(
        countOf('''
enum Size {
  small,
  large;

  bool get isSmall => this == small;

  Size other() => this == small ? large : small;

  static Size parse(String text) => Size.values.byName(text);
}
'''),
        2,
      );
      expect(
        countOf('''
extension type Cents(int value) {
  Cents plus(Cents other) => Cents(value + other.value);
}
'''),
        1,
      );
    });
  });

  group('the methods per class do not count', () {
    test('a constructor, named, unnamed or a factory', () {
      expect(
        countOf('''
class Cart {
  Cart(this.items);

  Cart.empty() : items = [];

  factory Cart.of(List<int> items) => Cart(items);

  final List<int> items;
}
'''),
        0,
      );
    });

    test('a getter or a setter, which belong to a property as a field '
        'does', () {
      expect(
        countOf('''
class Cart {
  int _count = 0;

  int get count => _count;

  set count(int value) => _count = value;

  static int get limit => 10;

  void clear() => _count = 0;
}
'''),
        1,
      );
    });

    test('a field, or a function declared inside a method', () {
      expect(
        countOf('''
class Cart {
  final void Function() onClear = () {};

  void clear() {
    void inner() {}
    inner();
  }
}
'''),
        1,
      );
    });

    test('anything for a class with no member', () {
      expect(countOf('class Cart {}\n'), 0);
      expect(countOf('class Cart;\n'), 0);
    });
  });
}
