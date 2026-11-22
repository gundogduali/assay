import 'package:analyzer/diagnostic/diagnostic.dart';
import 'package:assay/assay.dart';
import 'package:test/test.dart';

import '../support/analyzer_host.dart';

/// The analyzer-host tests of `max_function_length`. They state the same
/// places as the own-harness tests in `max_function_length_test.dart`; the two
/// files are kept in step.
void main() {
  const rule = MaxFunctionLength();

  /// The range of [text], the name of a function or the parameter list of a
  /// closure, which starts at [line]:[column].
  ViolationRange at(int line, int column, String text) => ViolationRange(
    startLine: line,
    startColumn: column,
    endLine: line,
    endColumn: column + text.length,
  );

  /// Asserts that the rule reports [source] at exactly [places] when its
  /// limit is [max], and when it has none if [max] is `null`.
  Future<void> expectViolations(
    String source,
    List<ViolationRange> places, {
    required int? max,
  }) => inAnalyzerHost(
    rule,
    (host) => host.assertViolations(source, places),
    parameters: SetRuleParameters(values: {'max': ?max}),
  );

  group('max_function_length reports in the analyzer host', () {
    test('a function with more lines of code than the limit, at its '
        'name, at info severity, with a message that names its '
        'length and the limit, and with the how-to-fix text of the '
        'rule', () async {
      await inAnalyzerHost(rule, (host) async {
        await host.assertViolations(
          '''
int total(int first, int second) {
  var sum = first;
  sum += second;
  return sum;
}
''',
          [at(1, 5, 'total')],
        );

        final diagnostic = host.violationsAmong(host.result.diagnostics).single;
        expect(diagnostic.severity, Severity.info);
        expect(
          diagnostic.message,
          'This function has 5 lines of code, which is over the limit of 3.',
        );
        expect(diagnostic.correctionMessage, rule.howToFix);
      }, parameters: const SetRuleParameters(values: {'max': 3}));
    });

    test('a function that is one line over the limit', () async {
      await expectViolations(
        '''
int total(int first, int second) {
  var sum = first;
  sum += second;
  return sum;
}
''',
        [at(1, 5, 'total')],
        max: 4,
      );
    });

    test('a method, a getter, a setter, an operator and a '
        'constructor that has a body, each at its name', () async {
      await expectViolations(
        '''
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
''',
        [
          at(2, 3, 'Cart'),
          at(6, 3, 'Cart.copy'),
          at(12, 11, 'twice'),
          at(17, 7, 'half'),
          at(21, 17, '+'),
          at(25, 8, 'check'),
        ],
        max: 2,
      );
    });

    test('a local function at its name and a closure at its '
        'parameter list', () async {
      await expectViolations(
        '''
external void each(List<int> items, void Function(int item) visit);

void report(List<int> items) {
  void line(int item) {
    print(item);
  }

  each(items, (item) {
    line(item);
  });
}
''',
        [at(3, 6, 'report'), at(4, 8, 'line'), at(8, 15, '(item)')],
        max: 2,
      );
    });

    test('a function for the lines of a function declared inside it, '
        'which is not over the limit itself', () async {
      await expectViolations(
        '''
external void each(List<int> items, void Function(int item) visit);

void report(List<int> items) {
  each(items, (item) {
    print(item);
    print(item * 2);
  });
}
''',
        [at(3, 6, 'report')],
        max: 4,
      );
    });

    test('an expression body that runs over more lines than the '
        'limit', () async {
      await expectViolations(
        '''
int total(int first, int second) =>
    first +
    second;
''',
        [at(1, 5, 'total')],
        max: 2,
      );
    });

    test('a function of one line when the limit is 0, with a message '
        'that says one line', () async {
      await inAnalyzerHost(rule, (host) async {
        await host.assertViolations(
          '''
void close() {}
''',
          [at(1, 6, 'close')],
        );

        final diagnostic = host.violationsAmong(host.result.diagnostics).single;
        expect(
          diagnostic.message,
          'This function has 1 line of code, which is over the limit of 0.',
        );
      }, parameters: const SetRuleParameters(values: {'max': 0}));
    });
  });

  group('max_function_length does not report in the analyzer host', () {
    test('a function whose length equals the limit', () async {
      await expectViolations(
        '''
int total(int first, int second) {
  var sum = first;
  sum += second;
  return sum;
}
''',
        const [],
        max: 5,
      );
    });

    test('a function that is shorter than the limit', () async {
      await expectViolations(
        '''
int total(int first, int second) {
  var sum = first;
  sum += second;
  return sum;
}
''',
        const [],
        max: 6,
      );
    });

    test('a function for its blank lines and for the lines that hold '
        'only a comment', () async {
      await expectViolations(
        '''
int total(int first, int second) {
  // Start from the first.

  var sum = first;

  /* Then add
     the second. */
  sum += second; // The sum of both.

  /// Done.
  return sum;
}
''',
        const [],
        max: 5,
      );
    });

    test('a function for what stands before its body: documentation, '
        'annotations, a signature over several lines, the '
        'initializers of a constructor', () async {
      await expectViolations(
        '''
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
''',
        const [],
        max: 3,
      );
    });

    test('a declaration with no body, however long it is written', () async {
      await expectViolations(
        '''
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
''',
        const [],
        max: 0,
      );
    });

    test('any function when no limit is given', () async {
      await expectViolations(
        '''
int total(int first, int second) {
  var sum = first;
  sum += second;
  return sum;
}
''',
        const [],
        max: null,
      );
    });
  });
}
