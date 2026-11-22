import 'package:analyzer/diagnostic/diagnostic.dart';
import 'package:assay/assay.dart';
import 'package:test/test.dart';

import '../support/analyzer_host.dart';

/// The analyzer-host tests of `max_cyclomatic_complexity`. They state the same
/// places as the own-harness tests in `max_cyclomatic_complexity_test.dart`;
/// the two files are kept in step.
void main() {
  const rule = MaxCyclomaticComplexity();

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

  group('max_cyclomatic_complexity reports in the analyzer host', () {
    test('a function with a higher cyclomatic complexity than the '
        'limit, at its name, at info severity, with a message that '
        'names its complexity and the limit, and with the '
        'how-to-fix text of the rule', () async {
      await inAnalyzerHost(rule, (host) async {
        await host.assertViolations(
          '''
int grade(int score) {
  if (score > 90) return 1;
  if (score > 70) return 2;
  if (score > 50) return 3;
  return 4;
}
''',
          [at(1, 5, 'grade')],
        );

        final diagnostic = host.violationsAmong(host.result.diagnostics).single;
        expect(diagnostic.severity, Severity.info);
        expect(
          diagnostic.message,
          'This function has a cyclomatic complexity of 4, which is over the limit of 2.',
        );
        expect(diagnostic.correctionMessage, rule.howToFix);
      }, parameters: const SetRuleParameters(values: {'max': 2}));
    });

    test('a function whose complexity is one over the limit', () async {
      await expectViolations(
        '''
int grade(int score) {
  if (score > 90) return 1;
  if (score > 70) return 2;
  if (score > 50) return 3;
  return 4;
}
''',
        [at(1, 5, 'grade')],
        max: 3,
      );
    });

    test('a function for each kind of branch point: an if, a loop, a '
        'case, a catch clause, a conditional expression, a &&, a || '
        'and a ??', () async {
      await expectViolations(
        '''
int weigh(List<int> items, int? bonus, bool strict) {
  var sum = bonus ?? 0;
  for (final item in items) {
    if (item < 0 && strict || item > 1000) {
      continue;
    }
    switch (item) {
      case 0:
        sum += 1;
      default:
        sum += item > 100 ? 100 : item;
    }
  }
  try {
    return 100 ~/ sum;
  } catch (error) {
    return 0;
  }
}
''',
        [at(1, 5, 'weigh')],
        max: 8,
      );
    });

    test('a method, a getter, a setter, an operator and a '
        'constructor that has a body, each at its name', () async {
      await expectViolations(
        '''
class Cart {
  Cart(int count) : count = count < 0 ? 0 : count {
    check();
  }

  Cart.copy(Cart? other) : count = 0 {
    if (other != null) count = other.count;
  }

  int count;

  int get twice => count > 0 ? count * 2 : 0;

  set half(int value) {
    if (value > 0) count = value * 2;
  }

  Cart operator +(Cart? other) => Cart(count + (other?.count ?? 0));

  void check() {
    if (count < 0) count = 0;
  }
}
''',
        [
          at(2, 3, 'Cart'),
          at(6, 3, 'Cart.copy'),
          at(12, 11, 'twice'),
          at(14, 7, 'half'),
          at(18, 17, '+'),
          at(20, 8, 'check'),
        ],
        max: 1,
      );
    });

    test('a local function at its name and a closure at its '
        'parameter list for their own branch points, and not the '
        'function around them', () async {
      await expectViolations(
        '''
external List<int> where(List<int> items, bool Function(int item) wanted);

List<int> select(List<int> items, int low, int high) {
  bool inside(int item) {
    if (item < low) return false;
    return item <= high;
  }

  return where(items, (item) => item.isEven && inside(item));
}
''',
        [at(4, 8, 'inside'), at(9, 23, '(item)')],
        max: 1,
      );
    });
  });

  group('max_cyclomatic_complexity does not report in the analyzer host', () {
    test('a function whose complexity equals the limit', () async {
      await expectViolations(
        '''
int grade(int score) {
  if (score > 90) return 1;
  if (score > 70) return 2;
  if (score > 50) return 3;
  return 4;
}
''',
        const [],
        max: 4,
      );
    });

    test('a function whose complexity is under the limit', () async {
      await expectViolations(
        '''
int grade(int score) {
  if (score > 90) return 1;
  if (score > 70) return 2;
  if (score > 50) return 3;
  return 4;
}
''',
        const [],
        max: 5,
      );
    });

    test('a function whose branch points of every kind add up to the '
        'limit', () async {
      await expectViolations(
        '''
int weigh(List<int> items, int? bonus, bool strict) {
  var sum = bonus ?? 0;
  for (final item in items) {
    if (item < 0 && strict || item > 1000) {
      continue;
    }
    switch (item) {
      case 0:
        sum += 1;
      default:
        sum += item > 100 ? 100 : item;
    }
  }
  try {
    return 100 ~/ sum;
  } catch (error) {
    return 0;
  }
}
''',
        const [],
        max: 9,
      );
    });

    test('a function for the branch points of the functions declared '
        'inside it', () async {
      await expectViolations(
        '''
external void each(List<int> items, void Function(int item) visit);

void report(List<int> items, bool loud) {
  each(items, (item) {
    if (item > 0 && loud) print(item);
  });
  each(items, (item) {
    if (item < 0 || loud) print(-item);
  });
}
''',
        const [],
        max: 3,
      );
    });

    test('a function for an else, a default, a case that is only a '
        'wildcard and a finally', () async {
      await expectViolations(
        '''
String label(int count, bool loud) {
  String text;
  if (loud) {
    text = 'MANY';
  } else {
    text = 'many';
  }
  switch (count) {
    case 1:
      text = 'one';
    default:
      break;
  }
  try {
    return switch (count) {
      0 => 'none',
      _ => text,
    };
  } finally {
    print(count);
  }
}
''',
        const [],
        max: 4,
      );
    });

    test('a function for an operator that is no branch point: ??=, '
        '?. and !', () async {
      await expectViolations(
        '''
int length(String? text, int? fallback, bool exact) {
  fallback ??= 0;
  final measured = text?.length;
  return !exact ? fallback : measured!;
}
''',
        const [],
        max: 2,
      );
    });

    test('any function when no limit is given', () async {
      await expectViolations(
        '''
int weigh(List<int> items, int? bonus, bool strict) {
  var sum = bonus ?? 0;
  for (final item in items) {
    if (item < 0 && strict || item > 1000) {
      continue;
    }
    switch (item) {
      case 0:
        sum += 1;
      default:
        sum += item > 100 ? 100 : item;
    }
  }
  try {
    return 100 ~/ sum;
  } catch (error) {
    return 0;
  }
}
''',
        const [],
        max: null,
      );
    });
  });
}
