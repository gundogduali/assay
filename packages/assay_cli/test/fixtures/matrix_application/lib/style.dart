import 'tidy.dart';

/// A mixin that names its owner.
mixin Named {}

/// A base that is named.
class Base with Named {}

/// A panel, named once more.
class Panel extends Base with Named {}

/// A shape that asks for an area it does not have.
abstract class Shape {
  /// The area of the shape.
  @pragma('vm:prefer-inline')
  double get area;

  /// The width of the shape.
  double get width;
}

/// [items] added to [into].
void added(List<int> items, List<int> into) =>
    into.addAll(<int>[...items, ...[]]);

/// Whether [value] is a whole number.
int kind(Object value) => switch (value) {
  final int _ => 1,
  _ => 0,
};

/// Whether [prices] has a price for [name].
bool priced(Map<String, int> prices, String name) => prices.keys.contains(name);

/// [into] told about [value].
void told(int value, List<int> into) {
  switch (value) {
    case 1:
      into.add(value);
    case 2:
      into.add(value);
  }
}

/// The area and the width of [shape] together.
double sized(Shape shape) => shape.area + shape.width;

/// [length] in meters.
int metersOf(Length length) => length.meters;

/// The code of a style of its own, for the application to name.
List<Object> get styleCode => [
  [Panel.new, added, kind, priced, told, sized, metersOf],
  tidyCode,
];
