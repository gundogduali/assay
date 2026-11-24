import 'package:assay/assay.dart';
import 'package:test/test.dart';

import '../support/rule_harness.dart';

void main() {
  const rule = IdenticalOperands();

  /// A violation that covers [text], which starts at [line]:[column] and
  /// stays on that line.
  Matcher reportedAt(int line, int column, String text) => isViolationOf(
    'identical_operands',
    ViolationRange(
      startLine: line,
      startColumn: column,
      endLine: line,
      endColumn: column + text.length,
    ),
  );

  group('identical_operands declares', () {
    test('that it is a blocking Dart rule whose lowest preset is '
        'recommended', () {
      expect(rule.name, 'identical_operands');
      expect(rule.tier, Tier.blocking);
      expect(rule.scope, RuleScope.dart);
      expect(rule.lowestPreset, Preset.recommended);
      expect(rule.fix, isNull);
    });

    test('no rule parameters beyond the common two', () {
      expect(rule.parameterSchema.own, isEmpty);
    });

    test('a message and a how-to-fix text of one line each, and the address '
        'of its documentation page', () {
      expect(rule.message, isNot(contains('\n')));
      expect(rule.howToFix, isNot(contains('\n')));
      expect(rule.documentationAddress.pathSegments.last, rule.name);
    });
  });

  group('identical_operands reports', () {
    test('a comparison of a final field of one object with itself, with the '
        'message and the how-to-fix text of the rule', () async {
      final violations = await violationsOf(rule, '''
class Item {
  Item(this.id);
  final int id;
}

bool same(Item a, Item b) => a.id == a.id;
''');

      expect(violations, [reportedAt(6, 30, 'a.id == a.id')]);
      expect(violations.single.message, rule.message);
      expect(violations.single.howToFix, rule.howToFix);
    });

    test('each operator whose result is fixed or is the operand, on locals, '
        'parameters and constants', () async {
      final violations = await violationsOf(rule, '''
const limit = 10;

void run(int width, bool ready, String? name, int count) {
  print(width - width);
  print(ready && ready);
  print(ready || ready);
  print(name ?? name);
  print(count / count);
  print(count ~/ count);
  print(count % count);
  print(count ^ count);
  print(width < width);
  print(limit > limit);
  print(name != name);
}
''');

      expect(violations, [
        reportedAt(4, 9, 'width - width'),
        reportedAt(5, 9, 'ready && ready'),
        reportedAt(6, 9, 'ready || ready'),
        reportedAt(7, 9, 'name ?? name'),
        reportedAt(8, 9, 'count / count'),
        reportedAt(9, 9, 'count ~/ count'),
        reportedAt(10, 9, 'count % count'),
        reportedAt(11, 9, 'count ^ count'),
        reportedAt(12, 9, 'width < width'),
        reportedAt(13, 9, 'limit > limit'),
        reportedAt(14, 9, 'name != name'),
      ]);
    });

    test('identical with the same value twice, a value of an enum, a static '
        'final field, and the length of a list', () async {
      final violations = await violationsOf(rule, '''
enum Color { red, green }

class Defaults {
  static final start = DateTime(2020);
}

void run(Object next, List<int> items, Color color) {
  print(identical(next, next));
  print(Color.red == Color.red);
  print(Defaults.start == Defaults.start);
  print(items.length - items.length);
}
''');

      expect(violations, [
        reportedAt(8, 9, 'identical(next, next)'),
        reportedAt(9, 9, 'Color.red == Color.red'),
        reportedAt(10, 9, 'Defaults.start == Defaults.start'),
        reportedAt(11, 9, 'items.length - items.length'),
      ]);
    });

    test('the operation inside a larger one, and in parentheses', () async {
      final violations = await violationsOf(rule, '''
bool inRange(int low, int high, int value) =>
    value >= low && (high < high) && value <= high;
''');

      expect(violations, [reportedAt(2, 22, 'high < high')]);
    });
  });

  group('identical_operands does not report', () {
    test('a getter written in the source, which can give another value the '
        'second time, nor a getter of the SDK that is not known to only '
        'read', () async {
      final violations = await violationsOf(rule, '''
class Clock {
  int _ticks = 0;
  int get ticks => _ticks++;
}

void run(Clock clock, Stopwatch watch) {
  print(clock.ticks - clock.ticks);
  print(watch.elapsedMicroseconds - watch.elapsedMicroseconds);
}
''');

      expect(violations, isEmpty);
    });

    test('a field that is not final, an index operator, a call, and a '
        'collection that is created anew', () async {
      final violations = await violationsOf(rule, '''
class Counter {
  int count = 0;

  bool check(List<int> items, int Function() next) =>
      count - count == 0 &&
      items[0] == items[0] &&
      next() == next() &&
      [1] == [1];
}
''');

      expect(violations, isEmpty);
    });

    test('a comparison that tests for NaN: a double, a num, a type parameter '
        'bounded by num, dynamic and Object, with == and with <=', () async {
      final violations = await violationsOf(rule, '''
void run<T extends num>(double d, num n, T t, dynamic x, Object o) {
  print(d == d);
  print(d != d);
  print(n <= n);
  print(t == t);
  print(x == x);
  print(o == o);
  print(d >= d);
}
''');

      expect(violations, isEmpty);
    });

    test('an equality that a class declares for itself, which a test '
        'compares with itself on purpose', () async {
      final violations = await violationsOf(rule, '''
class Point {
  const Point(this.x);
  final int x;

  @override
  bool operator ==(Object other) => other is Point && other.x == x;

  @override
  int get hashCode => x;
}

bool reflexive(Point p) => p == p;
''');

      expect(violations, isEmpty);
    });

    test('an operator that the core library does not declare, and operators '
        'whose result is not fixed', () async {
      final violations = await violationsOf(rule, '''
class Vector {
  const Vector(this.x);
  final int x;
  Vector operator -(Vector other) => Vector(x - other.x + 1);
}

void run(Vector v, int n, bool b) {
  print(v - v);
  print(n + n);
  print(n * n);
  print(b & b);
}
''');

      expect(violations, isEmpty);
    });

    test('two literals, which literal_only_boolean_expressions reports, and '
        'operands that differ', () async {
      final violations = await violationsOf(rule, '''
class Item {
  Item(this.id);
  final int id;
}

void run(Item a, Item b, int x) {
  print(1 == 1);
  print('a' != 'a');
  print(a.id == b.id);
  print(x - (x));
}
''');

      expect(violations, isEmpty);
    });
  });

  group("identical_operands, in assay's engine,", () {
    test('is silenced by a suppression that names it by its name alone, '
        'with its justification', () async {
      final violations = await violationsOf(rule, '''
void run(int width) {
  // The width is compared with itself to keep the call shape of the test.
  // ignore: identical_operands
  print(width - width);
  print(width - width);
}
''');

      expect(violations, [reportedAt(5, 9, 'width - width')]);
    });
  });
}
