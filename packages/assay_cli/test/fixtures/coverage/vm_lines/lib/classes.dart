abstract class Shape {
  const Shape();

  double get area;

  String describe() => 'shape of $area';
}

class Square extends Shape {
  const Square(this.side);

  final double side;

  @override
  double get area => side * side;
}

class Rectangle extends Shape {
  Rectangle(this.width, this.height)
    : assert(width >= 0),
      diagonal = width + height;

  Rectangle.square(double side) : this(side, side);

  factory Rectangle.unit() {
    return Rectangle(1, 1);
  }

  factory Rectangle.fromJson(Map<String, double> json) =>
      Rectangle(json['w']!, json['h']!);

  final double width;
  final double height;
  final double diagonal;
  var label = 'rect';
  late var lazyLabel = label.toUpperCase();
  // dart format off
  final List<int> sizes = [
    1,
    2,
  ];
  // dart format on
  static int count = 0;
  static final registry = <String>[];
  static const kind = 'rectangle';

  @override
  double get area {
    return width * height;
  }

  set area2(double value) {
    label = '$value';
  }

  void noop() {}

  void neverCalled() {
    print('never');
  }
}

class Counter {
  Counter();

  Counter.named({this.value = 0});

  int value = 0;

  void increment() => value++;
}

class WithBody {
  WithBody(int x) {
    print(x);
  }

  WithBody.empty() {}

  WithBody.withSuper() : super();
}

class Sub extends Counter {
  Sub() : super.named(value: 1);
  // dart format off
  Sub.other(int v)
      : super.named(
          value: v,
        );
  // dart format on
}

mixin Greeter {
  String greet() => 'hi';

  String greetLong() {
    return 'hello';
  }
}

class UsesMixin with Greeter {}

enum Colour {
  red,
  green('g'),
  blue;

  const Colour([this.code = 'x']);

  final String code;

  String get upper => code.toUpperCase();
}

extension Twice on int {
  int get twice => this * 2;

  int thrice() {
    return this * 3;
  }
}

extension type Meters(double value) {
  Meters plus(Meters other) => Meters(value + other.value);
}

class Fields {
  Fields(this.a);
  final int a;
  final int b = 2;
  final c = DateTime.now();
  static var d = DateTime.now();
  late final e = a + 1;
  int? f;
  final g = const [1, 2];
}
