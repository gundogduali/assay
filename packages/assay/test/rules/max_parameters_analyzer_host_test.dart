import 'package:analyzer/diagnostic/diagnostic.dart';
import 'package:assay/assay.dart';
import 'package:test/test.dart';

import '../support/analyzer_host.dart';

/// The analyzer-host tests of `max_parameters`. They state the same places as
/// the own-harness tests in `max_parameters_test.dart`; the two files are kept
/// in step.
void main() {
  const rule = MaxParameters();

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

  group('max_parameters reports in the analyzer host', () {
    test('a function with more parameters than the limit, at its '
        'name, at info severity, with a message that names its '
        'parameter count and the limit, and with the how-to-fix '
        'text of the rule', () async {
      await inAnalyzerHost(rule, (host) async {
        await host.assertViolations(
          '''
int volume(int width, int height, int depth, int scale) {
  return width * height * depth * scale;
}
''',
          [at(1, 5, 'volume')],
        );

        final diagnostic = host.violationsAmong(host.result.diagnostics).single;
        expect(diagnostic.severity, Severity.info);
        expect(
          diagnostic.message,
          'This function has 4 parameters, which is over the limit of 2.',
        );
        expect(diagnostic.correctionMessage, rule.howToFix);
      }, parameters: const SetRuleParameters(values: {'max': 2}));
    });

    test('a function with one parameter more than the limit', () async {
      await expectViolations(
        '''
int volume(int width, int height, int depth, int scale) {
  return width * height * depth * scale;
}
''',
        [at(1, 5, 'volume')],
        max: 3,
      );
    });

    test('a function with one parameter when the limit is 0, with a '
        'message that says one parameter', () async {
      await inAnalyzerHost(rule, (host) async {
        await host.assertViolations(
          '''
int twice(int value) => value * 2;
''',
          [at(1, 5, 'twice')],
        );

        final diagnostic = host.violationsAmong(host.result.diagnostics).single;
        expect(
          diagnostic.message,
          'This function has 1 parameter, which is over the limit of 0.',
        );
      }, parameters: const SetRuleParameters(values: {'max': 0}));
    });

    test('a function for its positional, its optional and its named '
        'parameters together', () async {
      await expectViolations(
        '''
int area(int width, int height, [int scale = 1]) => width * height * scale;

int padded(int width, {required int left, int right = 0}) =>
    width + left + right;
''',
        [at(1, 5, 'area'), at(3, 5, 'padded')],
        max: 2,
      );
    });

    test('a constructor that has a body for the parameters that '
        'initialize a field or are passed on to the superclass', () async {
      await expectViolations(
        '''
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
''',
        [at(8, 3, 'Box')],
        max: 2,
      );
    });

    test('a method, a setter, an operator and a constructor that has '
        'a body, each at its name', () async {
      await expectViolations(
        '''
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
''',
        [
          at(2, 3, 'Cart'),
          at(6, 3, 'Cart.copy'),
          at(12, 7, 'half'),
          at(16, 17, '+'),
          at(20, 8, 'check'),
        ],
        max: 0,
      );
    });

    test('a declaration with no body: an abstract method and an '
        'external function', () async {
      await expectViolations(
        '''
abstract class Store {
  void save(String key, String value);
}

external int scale(int value, int factor);
''',
        [at(2, 8, 'save'), at(5, 14, 'scale')],
        max: 1,
      );
    });

    test('a local function at its name and a closure at its '
        'parameter list for their own parameters, and not the '
        'function around them', () async {
      await expectViolations(
        '''
typedef Add = int Function(int sum, int item, int index);

external int fold(List<int> items, Add add);

int total(List<int> items) {
  int weighted(int item, int weight, int offset) => item * weight + offset;

  return fold(items, (sum, item, index) => sum + weighted(item, 2, index));
}
''',
        [at(6, 7, 'weighted'), at(8, 22, '(sum, item, index)')],
        max: 2,
      );
    });
  });

  group('max_parameters does not report in the analyzer host', () {
    test('a function whose parameter count equals the limit', () async {
      await expectViolations(
        '''
int volume(int width, int height, int depth, int scale) {
  return width * height * depth * scale;
}
''',
        const [],
        max: 4,
      );
    });

    test('a function with fewer parameters than the limit', () async {
      await expectViolations(
        '''
int volume(int width, int height, int depth, int scale) {
  return width * height * depth * scale;
}
''',
        const [],
        max: 5,
      );
    });

    test('a function for the parameters of the functions declared '
        'inside it', () async {
      await expectViolations(
        '''
typedef Add = int Function(int sum, int item);

external int fold(List<int> items, Add add);

int total(List<int> items, int weight) {
  int weighted(int item, int factor) => item * factor;

  return fold(items, (sum, item) => sum + weighted(item, weight));
}
''',
        const [],
        max: 2,
      );
    });

    test('a getter, which has no parameter list, and a function with '
        'an empty one', () async {
      await expectViolations(
        '''
int get answer => 42;

int now() => 0;

class Cart {
  int get count => 0;
}
''',
        const [],
        max: 0,
      );
    });

    test(
      'a constructor with no body, however many parameters it has',
      () async {
        await expectViolations(
          '''
class Box {
  const Box(this.width, this.height, this.depth, {this.scale = 1});

  const Box.flat(int width, int height, int scale)
    : this(width, height, 0, scale: scale);

  final int width;
  final int height;
  final int depth;
  final int scale;
}
''',
          const [],
          max: 1,
        );
      },
    );

    test('a function for its type parameters, or for the parameters '
        'of a parameter that is itself a function', () async {
      await expectViolations(
        '''
T pick<T, U, V>(T first, U second) => first;

void each(
  List<int> items,
  void Function(int item, int index, int total) visit,
) {}
''',
        const [],
        max: 2,
      );
    });

    test('any function when no limit is given', () async {
      await expectViolations(
        '''
int volume(int width, int height, int depth, int scale) {
  return width * height * depth * scale;
}
''',
        const [],
        max: null,
      );
    });
  });
}
