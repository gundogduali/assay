import 'package:assay/assay.dart';
import 'package:assay_cli/assay_cli.dart';
import 'package:test/test.dart';

import '../support/rule_harness.dart';

void main() {
  const rule = MaxParameters();

  /// A violation that covers [text], the name of a function or the
  /// parameter list of a closure, which starts at [line]:[column].
  Matcher reportedAt(int line, int column, String text) => isViolationOf(
    'max_parameters',
    ViolationRange(
      startLine: line,
      startColumn: column,
      endLine: line,
      endColumn: column + text.length,
    ),
  );

  /// The violations of the rule in [source] when its limit is [max], and
  /// when it has none if [max] is `null`.
  Future<List<ResultViolation>> violationsUnder(int? max, String source) =>
      violationsOf(rule, source, parameters: {'max': ?max});

  group('max_parameters declares', () {
    test('that it is an advisory Dart rule', () {
      expect(rule.name, 'max_parameters');
      expect(rule.tier, Tier.advisory);
      expect(rule.scope, RuleScope.dart);
    });

    test('the rule parameter max, a limit that the rule gives no number', () {
      expect(
        rule.parameterSchema.parameters.map((parameter) => parameter.name),
        ['enabled', 'exclude', 'max'],
      );

      final max = rule.parameterSchema.find('max');
      expect(max, isA<LimitRuleParameter>());
      expect(max?.defaultValue, const Limit.none());
    });

    test('a message and a how-to-fix text of one line each', () {
      expect(rule.message, isNotEmpty);
      expect(rule.message, isNot(contains('\n')));
      expect(rule.howToFix, isNotEmpty);
      expect(rule.howToFix, isNot(contains('\n')));
    });

    test('the address of its documentation page', () {
      expect(rule.documentationAddress.pathSegments.last, 'max_parameters');
    });
  });

  group('max_parameters reports', () {
    test('a function with more parameters than the limit, at its '
        'name, with a message that names its parameter count and '
        'the limit, and with the how-to-fix text of the rule', () async {
      final violations = await violationsOf(
        rule,
        '''
int volume(int width, int height, int depth, int scale) {
  return width * height * depth * scale;
}
''',
        parameters: {'max': 2},
      );

      expect(violations, [reportedAt(1, 5, 'volume')]);
      expect(
        violations.single.message,
        'This function has 4 parameters, which is over the limit of 2.',
      );
      expect(violations.single.howToFix, rule.howToFix);
    });

    test('a function with one parameter more than the limit', () async {
      final violations = await violationsUnder(3, '''
int volume(int width, int height, int depth, int scale) {
  return width * height * depth * scale;
}
''');

      expect(violations, [reportedAt(1, 5, 'volume')]);
    });

    test('a function with one parameter when the limit is 0, with a '
        'message that says one parameter', () async {
      final violations = await violationsUnder(0, '''
int twice(int value) => value * 2;
''');

      expect(violations, [reportedAt(1, 5, 'twice')]);
      expect(
        violations.single.message,
        'This function has 1 parameter, which is over the limit of 0.',
      );
    });

    test('a function for its positional, its optional and its named '
        'parameters together', () async {
      final violations = await violationsUnder(2, '''
int area(int width, int height, [int scale = 1]) => width * height * scale;

int padded(int width, {required int left, int right = 0}) =>
    width + left + right;
''');

      expect(violations, [
        reportedAt(1, 5, 'area'),
        reportedAt(3, 5, 'padded'),
      ]);
    });

    test('a constructor that has a body for the parameters that '
        'initialize a field or are passed on to the superclass', () async {
      final violations = await violationsUnder(2, '''
class Shape {
  Shape(this.name);

  final String name;
}

class Box extends Shape {
  Box(super.name, this.width, {required this.height}) {
    print(name);
  }

  final int width;
  final int height;
}
''');

      expect(violations, [reportedAt(8, 3, 'Box')]);
    });

    test('a method, a setter, an operator and a constructor that has '
        'a body, each at its name', () async {
      final violations = await violationsUnder(0, '''
class Cart {
  Cart(this.count) {
    check(0);
  }

  Cart.copy(Cart other) : count = other.count {
    check(0);
  }

  int count;

  set half(int value) {
    count = value * 2;
  }

  Cart operator +(Cart other) {
    return Cart(count + other.count);
  }

  void check(int low) {
    if (count < low) count = low;
  }
}
''');

      expect(violations, [
        reportedAt(2, 3, 'Cart'),
        reportedAt(6, 3, 'Cart.copy'),
        reportedAt(12, 7, 'half'),
        reportedAt(16, 17, '+'),
        reportedAt(20, 8, 'check'),
      ]);
    });

    test('a declaration with no body: an abstract method and an '
        'external function', () async {
      final violations = await violationsUnder(1, '''
abstract class Store {
  void save(String key, String value);
}

external int scale(int value, int factor);
''');

      expect(violations, [
        reportedAt(2, 8, 'save'),
        reportedAt(5, 14, 'scale'),
      ]);
    });

    test('a local function at its name and a closure at its '
        'parameter list for their own parameters, and not the '
        'function around them', () async {
      final violations = await violationsUnder(2, '''
typedef Add = int Function(int sum, int item, int index);

external int fold(List<int> items, Add add);

int total(List<int> items) {
  int weighted(int item, int weight, int offset) => item * weight + offset;

  return fold(items, (sum, item, index) => sum + weighted(item, 2, index));
}
''');

      expect(violations, [
        reportedAt(6, 7, 'weighted'),
        reportedAt(8, 22, '(sum, item, index)'),
      ]);
    });
  });

  group('max_parameters does not report', () {
    test('a function whose parameter count equals the limit', () async {
      final violations = await violationsUnder(4, '''
int volume(int width, int height, int depth, int scale) {
  return width * height * depth * scale;
}
''');

      expect(violations, isEmpty);
    });

    test('a function with fewer parameters than the limit', () async {
      final violations = await violationsUnder(5, '''
int volume(int width, int height, int depth, int scale) {
  return width * height * depth * scale;
}
''');

      expect(violations, isEmpty);
    });

    test('a function for the parameters of the functions declared '
        'inside it', () async {
      final violations = await violationsUnder(2, '''
typedef Add = int Function(int sum, int item);

external int fold(List<int> items, Add add);

int total(List<int> items, int weight) {
  int weighted(int item, int factor) => item * factor;

  return fold(items, (sum, item) => sum + weighted(item, weight));
}
''');

      expect(violations, isEmpty);
    });

    test('a getter, which has no parameter list, and a function with '
        'an empty one', () async {
      final violations = await violationsUnder(0, '''
int get answer => 42;

int now() => 0;

class Cart {
  int get count => 0;
}
''');

      expect(violations, isEmpty);
    });

    test(
      'a constructor with no body, however many parameters it has',
      () async {
        final violations = await violationsUnder(1, '''
class Box {
  const Box(this.width, this.height, this.depth, {this.scale = 1});

  const Box.flat(int width, int height, int scale)
    : this(width, height, 0, scale: scale);

  final int width;
  final int height;
  final int depth;
  final int scale;
}
''');

        expect(violations, isEmpty);
      },
    );

    test('a function for its type parameters, or for the parameters '
        'of a parameter that is itself a function', () async {
      final violations = await violationsUnder(2, '''
T pick<T, U, V>(T first, U second) => first;

void each(
  List<int> items,
  void Function(int item, int index, int total) visit,
) {}
''');

      expect(violations, isEmpty);
    });

    test('any function when no limit is given', () async {
      final violations = await violationsUnder(null, '''
int volume(int width, int height, int depth, int scale) {
  return width * height * depth * scale;
}
''');

      expect(violations, isEmpty);
    });
  });
}
