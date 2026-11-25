import 'dart:math' as math;

/// A documented function.
@pragma('vm:entry-point')
int documented(int x) {
  return x;
}

// dart format off
final named =
    DateTime.now();
// dart format on

final folded = 1 + 2;

final listed = [1, 2];

final interpolatedTop = 'a${math.pi}';

// dart format off
int
    splitDeclaration() {
  return 1;
}
// dart format on

class Base {
  int value = 1;

  int method() => 1;

  /// Doc comment.
  @override
  // A plain comment.
  String toString() {
    return 'Base';
  }

  int operator +(Base other) => value + other.value;
}

class Child extends Base {
  @override
  int method() {
    return super.method();
  }

  int useThis() {
    return this.value;
  }
}

enum Level { low, high }

int probes(int? x, bool flag, Base b, List<int> list) {
  if (flag) {
    flag = false;
  }
  if (x != null) {
    flag = true;
  }
  final y = x ?? 0;
  final z = b?.value;
  final n = !flag;
  final c = flag ? 1 : 2;
  final w = x!;
  final copy = y;
  final record = (1, 2);
  final constant = const Base2();
  final level = Level.high;
  final max = math.max(1, 2);
  final st = Base2.make();
  b.value = 3;
  list[0] = 1;
  final first = list[0];
  void local() {
    print('local');
  }

  local();
  // dart format off
  list.forEach(
    (e) {
      print(e);
    },
  );
  // dart format on
  try {
    print(1);
  } catch (e) {
    rethrow;
  }
  switch (x) {
    case 1:
      return 1;
    case > 5:
      return 2;
    case int v when v < 0:
      return 3;
  }
  if (b case Child()) {
    return 4;
  }
  final [a, ...] = list;
  final text = 'plain';
  return y +
      (z ?? 0) +
      (n ? 1 : 0) +
      c +
      w +
      copy +
      record.$1 +
      constant.hashCode +
      level.index +
      max +
      st.hashCode +
      first +
      a +
      text.length;
}

class Base2 {
  const Base2();

  static Base2 make() => const Base2();
}

extension type Id(int raw) {
  Id.zero() : this(0);

  int get twice => raw * 2;
}

abstract class Abstract {
  void abstractMethod();
  external void externalMethod();
}

class Redirect {
  Redirect();
  factory Redirect.other() = Redirect;
}

class Lazy {
  Lazy();
  late final int value = compute();
  int compute() => 1;
}
