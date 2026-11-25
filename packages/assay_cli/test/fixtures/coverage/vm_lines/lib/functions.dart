import 'dart:async';

export 'classes.dart';

const limit = 3;
final started = DateTime.now();
var counter = 0;
late final lazy = compute(2);
// dart format off
int untouched = compute(
  4,
);
// dart format on

int compute(int x) {
  var y = x * 2;
  if (y > limit) {
    y = y - 1;
  } else {
    y = y + 1;
  }
  for (var i = 0; i < x; i++) {
    counter++;
  }
  return y;
}

int arrow(int x) => x + 1;

// dart format off
int arrowLong(int x) =>
    x +
    compute(
      x,
    );
// dart format on

String describe(Object o) {
  switch (o) {
    case int():
      return 'int';
    case String s when s.isEmpty:
      return 'empty';
    default:
      return 'other';
  }
}

String describeExpression(Object o) => switch (o) {
  int() => 'int',
  String() => 'string',
  _ => 'other',
};

Future<int> later(int x) async {
  await Future<void>.delayed(Duration.zero);
  final result = x + 1;
  return result;
}

Stream<int> numbers() async* {
  yield 1;
  yield 2;
}

Iterable<int> lazyNumbers() sync* {
  yield 1;
}

void neverCalled() {
  print('never');
  // dart format off
  final list = [
    1,
    2,
  ];
  // dart format on
  list.forEach((e) {
    print(e);
  });
}

int withTry(int x) {
  try {
    if (x < 0) throw ArgumentError('negative');
    return x;
  } on ArgumentError catch (e) {
    print(e);
    return 0;
  } finally {
    counter += 1;
  }
}

String interpolated(String name) {
  // dart format off
  final text = 'Hello, '
      '$name, '
      'welcome';
  // dart format on
  assert(name.isNotEmpty, 'name must not be empty');
  return text;
}

void loops(List<int> values) {
  var i = 0;
  while (i < values.length) {
    i++;
  }
  do {
    i--;
  } while (i > 0);
  for (final value in values) {
    counter += value;
  }
}

void closures() {
  final add = (int a, int b) => a + b;
  final mul = (int a, int b) {
    return a * b;
  };
  add(1, 2);
  mul(2, 3);
  final cascade = StringBuffer()
    ..write('a')
    ..write('b');
  cascade.toString();
}

void emptyFunction() {}

void multilineCall() {
  // dart format off
  compute(
    1,
  );
  // dart format on
  print(
    'a'
    'b',
  );
}

int get topGetter => counter;

set topSetter(int value) {
  counter = value;
}

typedef Callback = void Function();
