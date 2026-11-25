/// A price in cents, grouped as if in thousands.
const price = 1_000_00;

/// No names.
Iterable<String> noNames() => <String>[];

/// The sum of [start] and one, counted twice.
int both(int start) {
  var low = start;
  var high = low;
  low = high = high + 1;
  return low + high;
}

/// A span from [start], with a name.
(int, (int, String)) span(int start) => (start, (start, 'end'));

/// The [count] of things, with a label.
(int count, String) tally(int count) => (count, 'items');

/// A size of a box.
class Size {
  /// Creates a size of [width].
  const Size(this.width);

  /// Creates a size twice as wide as [width].
  const Size.twice(int width) : width = width + width;

  /// The width.
  final int width;
}

/// A box of a size.
class Box {
  /// Creates a box of [size].
  const Box(this.size);

  /// Creates a box of [size].
  factory Box.of(Size size) => Box(size);

  /// The size.
  final Size size;
}

/// A box twice as wide as [width].
Box boxed(int width) => .of(.twice(width));

/// A length in meters.
extension type Length(int value) {
  /// The length, under another name.
  int get meters => value;
}

/// [into] given a label where [labelled].
void label(List<String> into, {required bool labelled}) {
  const text = 'label';
  if (labelled) {
    into.add(text);
  }
}

/// The code of a tidy style, for the application to name.
List<Object> get tidyCode => [price, noNames, both, span, tally, boxed, label];
