import 'package:assay/assay.dart';
import 'package:assay_cli/assay_cli.dart';
import 'package:test/test.dart';

import '../support/rule_harness.dart';

void main() {
  const rule = MaxFunctionLength();

  /// A violation that covers [text], the name of a function or the
  /// parameter list of a closure, which starts at [line]:[column].
  Matcher reportedAt(int line, int column, String text) => isViolationOf(
    'max_function_length',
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

  group('max_function_length declares', () {
    test('that it is an advisory Dart rule', () {
      expect(rule.name, 'max_function_length');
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
      expect(
        rule.documentationAddress.pathSegments.last,
        'max_function_length',
      );
    });
  });

  group('max_function_length reports', () {
    test('a function with more lines of code than the limit, at its '
        'name, with a message that names its length and the limit, '
        'and with the how-to-fix text of the rule', () async {
      final violations = await violationsOf(
        rule,
        '''
int total(int first, int second) {
  var sum = first;
  sum += second;
  return sum;
}
''',
        parameters: {'max': 3},
      );

      expect(violations, [reportedAt(1, 5, 'total')]);
      expect(
        violations.single.message,
        'This function has 5 lines of code, which is over the limit of 3.',
      );
      expect(violations.single.howToFix, rule.howToFix);
    });

    test('a function that is one line over the limit', () async {
      final violations = await violationsUnder(4, '''
int total(int first, int second) {
  var sum = first;
  sum += second;
  return sum;
}
''');

      expect(violations, [reportedAt(1, 5, 'total')]);
    });

    test('a method, a getter, a setter, an operator and a '
        'constructor that has a body, each at its name', () async {
      final violations = await violationsUnder(2, '''
class Cart {
  Cart(this.count) {
    check();
  }

  Cart.copy(Cart other) : count = other.count {
    check();
  }

  int count;

  int get twice {
    final doubled = count * 2;
    return doubled;
  }

  set half(int value) {
    count = value * 2;
  }

  Cart operator +(Cart other) {
    return Cart(count + other.count);
  }

  void check() {
    if (count < 0) count = 0;
  }
}
''');

      expect(violations, [
        reportedAt(2, 3, 'Cart'),
        reportedAt(6, 3, 'Cart.copy'),
        reportedAt(12, 11, 'twice'),
        reportedAt(17, 7, 'half'),
        reportedAt(21, 17, '+'),
        reportedAt(25, 8, 'check'),
      ]);
    });

    test('a local function at its name and a closure at its '
        'parameter list', () async {
      final violations = await violationsUnder(2, '''
external void each(List<int> items, void Function(int item) visit);

void report(List<int> items) {
  void line(int item) {
    print(item);
  }

  each(items, (item) {
    line(item);
  });
}
''');

      expect(violations, [
        reportedAt(3, 6, 'report'),
        reportedAt(4, 8, 'line'),
        reportedAt(8, 15, '(item)'),
      ]);
    });

    test('a function for the lines of a function declared inside it, '
        'which is not over the limit itself', () async {
      final violations = await violationsUnder(4, '''
external void each(List<int> items, void Function(int item) visit);

void report(List<int> items) {
  each(items, (item) {
    print(item);
    print(item * 2);
  });
}
''');

      expect(violations, [reportedAt(3, 6, 'report')]);
    });

    test('an expression body that runs over more lines than the '
        'limit', () async {
      final violations = await violationsUnder(2, '''
int total(int first, int second) =>
    first +
    second;
''');

      expect(violations, [reportedAt(1, 5, 'total')]);
    });

    test('a function of one line when the limit is 0, with a message '
        'that says one line', () async {
      final violations = await violationsUnder(0, '''
void close() {}
''');

      expect(violations, [reportedAt(1, 6, 'close')]);
      expect(
        violations.single.message,
        'This function has 1 line of code, which is over the limit of 0.',
      );
    });
  });

  group('max_function_length does not report', () {
    test('a function whose length equals the limit', () async {
      final violations = await violationsUnder(5, '''
int total(int first, int second) {
  var sum = first;
  sum += second;
  return sum;
}
''');

      expect(violations, isEmpty);
    });

    test('a function that is shorter than the limit', () async {
      final violations = await violationsUnder(6, '''
int total(int first, int second) {
  var sum = first;
  sum += second;
  return sum;
}
''');

      expect(violations, isEmpty);
    });

    test('a function for its blank lines and for the lines that hold '
        'only a comment', () async {
      final violations = await violationsUnder(5, '''
int total(int first, int second) {
  // Start from the first.

  var sum = first;

  /* Then add
     the second. */
  sum += second; // The sum of both.

  /// Done.
  return sum;
}
''');

      expect(violations, isEmpty);
    });

    test('a function for what stands before its body: documentation, '
        'annotations, a signature over several lines, the '
        'initializers of a constructor', () async {
      final violations = await violationsUnder(3, '''
/// Adds [first] and [second]
/// and gives the sum.
@pragma('vm:prefer-inline')
int total(
  int first,
  int second,
) {
  return first + second;
}

class Range {
  Range(int low, int high)
    : low = low,
      high = high,
      width = high - low {
    print(width);
  }

  final int low;
  final int high;
  final int width;
}
''');

      expect(violations, isEmpty);
    });

    test('a declaration with no body, however long it is written', () async {
      final violations = await violationsUnder(0, '''
abstract class Shape {
  const Shape(
    this.name,
    this.sides,
  );

  final String name;
  final int sides;

  double area(
    double scale,
  );
}

external int now();
''');

      expect(violations, isEmpty);
    });

    test('any function when no limit is given', () async {
      final violations = await violationsUnder(null, '''
int total(int first, int second) {
  var sum = first;
  sum += second;
  return sum;
}
''');

      expect(violations, isEmpty);
    });
  });
}
