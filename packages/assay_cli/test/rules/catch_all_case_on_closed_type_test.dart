import 'package:assay/assay.dart';
import 'package:test/test.dart';

import '../support/rule_harness.dart';

void main() {
  const rule = CatchAllCaseOnClosedType();

  /// A violation that covers [text], which starts at [line]:[column] and
  /// stays on that line.
  Matcher reportedAt(int line, int column, String text) => isViolationOf(
    'catch_all_case_on_closed_type',
    ViolationRange(
      startLine: line,
      startColumn: column,
      endLine: line,
      endColumn: column + text.length,
    ),
  );

  group('catch_all_case_on_closed_type declares', () {
    test('that it is an advisory Dart rule whose lowest preset is strict, '
        'without a fix and without rule parameters of its own', () {
      expect(rule.name, 'catch_all_case_on_closed_type');
      expect(rule.tier, Tier.advisory);
      expect(rule.scope, RuleScope.dart);
      expect(rule.lowestPreset, Preset.strict);
      expect(rule.fix, isNull);
      expect(rule.parameterSchema.own, isEmpty);
    });

    test('a message and a how-to-fix text of one line each, and the address '
        'of its documentation page', () {
      expect(rule.message, isNot(contains('\n')));
      expect(rule.howToFix, isNot(contains('\n')));
      expect(rule.documentationAddress.pathSegments.last, rule.name);
    });
  });

  group('catch_all_case_on_closed_type reports', () {
    test(
      'a _ of a switch expression on an enum that stands in for one '
      'value, with the message and the how-to-fix text of the rule',
      () async {
        final violations = await violationsOf(rule, '''
enum Color { red, green, blue }

int run(Color color) => switch (color) {
  Color.red => 1,
  Color.green => 2,
  _ => 3,
};
''');

        expect(violations, [reportedAt(6, 3, '_')]);
        expect(violations.single.message, rule.message);
        expect(violations.single.howToFix, rule.howToFix);
      },
    );

    test('a case _ of a switch statement on an enum, values named in a '
        'logical-or pattern and in the old form, a variable that takes any '
        'value, and a dot shorthand', () async {
      final violations = await violationsOf(rule, '''
enum Color { red, green, blue, cyan }

void run(Color color) {
  switch (color) {
    case Color.red || Color.green:
      print(1);
    case _:
      print(2);
  }
  switch (color) {
    case Color.red:
    case Color.green:
      print(1);
    case final other:
      print(other);
  }
  final number = switch (color) {
    .red => 1,
    .green || .blue => 2,
    _ => 3,
  };
  print(number);
}
''');

      expect(violations, [
        reportedAt(7, 10, '_'),
        reportedAt(14, 10, 'final other'),
        reportedAt(20, 5, '_'),
      ]);
    });

    test('the default and the _ of a switch on a sealed class, with object '
        'patterns, typed variables, a sealed class below it and null of a '
        'nullable value', () async {
      final violations = await violationsOf(rule, '''
sealed class Shape {}

final class Circle extends Shape {}

final class Square extends Shape {}

sealed class Polygon extends Shape {}

final class Triangle extends Polygon {}

final class Hexagon implements Polygon {}

void run(Shape shape, Shape? maybe) {
  switch (shape) {
    case Circle():
    case Square _:
      print(1);
    default:
      print(2);
  }
  final number = switch (maybe) {
    Circle() || Square() => 1,
    Polygon polygon => polygon.hashCode,
    _ => 3,
  };
  print(number);
}
''');

      expect(violations, [
        reportedAt(18, 5, 'default'),
        reportedAt(24, 5, '_'),
      ]);
    });
    test('a catch-all beside a value named only under a when clause, which '
        'stands in for the values no case names', () async {
      final violations = await violationsOf(rule, '''
enum Color { red, green, blue }

int run(Color color, bool bright) => switch (color) {
  Color.red when bright => 1,
  _ => 2,
};
''');

      expect(violations, [reportedAt(5, 3, '_')]);
    });
  });

  group('catch_all_case_on_closed_type does not report', () {
    test('a catch-all that stands in for three values or more, and one '
        'beside cases that name every value, under a when clause or with a '
        'test of a field', () async {
      final violations = await violationsOf(rule, '''
enum Color { red, green, blue, cyan }

sealed class Shape {}

final class Circle extends Shape {
  int get size => 1;
}

final class Square extends Shape {}

int run(Color color, bool bright, Shape shape) {
  final first = switch (color) {
    Color.red => 1,
    _ => 2,
  };
  final second = switch (color) {
    Color.red || Color.green when bright => 1,
    Color.blue || Color.cyan when bright => 2,
    _ => 3,
  };
  final third = switch (shape) {
    Circle(size: 2) => 0,
    Square() => 1,
    _ => 2,
  };
  return first + second + third;
}
''');

      expect(violations, isEmpty);
    });

    test('the default of a switch statement on an enum, which the SDK lint '
        'no_default_cases reports', () async {
      final violations = await violationsOf(rule, '''
enum Color { red, green, blue }

void run(Color color) {
  switch (color) {
    case Color.red:
    case Color.green:
      print(1);
    default:
      print(2);
  }
}
''');

      expect(violations, isEmpty);
    });

    test('a switch on a type that is not closed, on a generic enum, on a '
        'sealed class with a generic subclass or an enum among its '
        'subtypes', () async {
      final violations = await violationsOf(rule, '''
enum Box<T> { empty, full }

sealed class Result {}

final class Done<T> extends Result {}

final class Failed extends Result {}

sealed class Mode {}

enum Fixed implements Mode { one }

final class Free extends Mode {}

void run(int count, Box<int> box, Result result, Mode mode) {
  print(switch (count) { 1 => 'one', _ => 'more' });
  print(switch (box) { Box.empty => 0, _ => 1 });
  print(switch (result) { Failed() => 0, _ => 1 });
  print(switch (mode) { Free() => 0, _ => 1 });
}
''');

      expect(violations, isEmpty);
    });
  });

  group("catch_all_case_on_closed_type, in assay's engine,", () {
    test('is silenced by a suppression that names it by its name alone, '
        'with its justification', () async {
      final violations = await violationsOf(rule, '''
enum Color { red, green, blue }

int run(Color color) => switch (color) {
  Color.red => 1,
  // Every color but red looks the same on this display.
  // ignore: catch_all_case_on_closed_type
  _ => 2,
};

int again(Color color) => switch (color) {
  Color.red => 1,
  _ => 2,
};
''');

      expect(violations, [reportedAt(12, 3, '_')]);
    });
  });
}
