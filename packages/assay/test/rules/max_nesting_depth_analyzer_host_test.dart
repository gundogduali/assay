import 'package:analyzer/diagnostic/diagnostic.dart';
import 'package:assay/assay.dart';
import 'package:test/test.dart';

import '../support/analyzer_host.dart';

/// The analyzer-host tests of `max_nesting_depth`. They state the same places
/// as the own-harness tests in `max_nesting_depth_test.dart`; the two files
/// are kept in step.
void main() {
  const rule = MaxNestingDepth();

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

  group('max_nesting_depth reports in the analyzer host', () {
    test('a function that nests its control flow deeper than the '
        'limit, at its name, at info severity, with a message that '
        'names its nesting depth and the limit, and with the '
        'how-to-fix text of the rule', () async {
      await inAnalyzerHost(rule, (host) async {
        await host.assertViolations(
          '''
int count(List<List<int>> rows) {
  var found = 0;
  for (final row in rows) {
    for (final cell in row) {
      if (cell > 0) {
        found++;
      }
    }
  }
  return found;
}
''',
          [at(1, 5, 'count')],
        );

        final diagnostic = host.violationsAmong(host.result.diagnostics).single;
        expect(diagnostic.severity, Severity.info);
        expect(
          diagnostic.message,
          'This function nests its control flow 3 levels deep, which is over the limit of 1.',
        );
        expect(diagnostic.correctionMessage, rule.howToFix);
      }, parameters: const SetRuleParameters(values: {'max': 1}));
    });

    test('a function whose nesting depth is one over the limit', () async {
      await expectViolations(
        '''
int count(List<List<int>> rows) {
  var found = 0;
  for (final row in rows) {
    for (final cell in row) {
      if (cell > 0) {
        found++;
      }
    }
  }
  return found;
}
''',
        [at(1, 5, 'count')],
        max: 2,
      );
    });

    test('a function for each kind of control-flow statement: a '
        'while, a do, a for, a switch, a try and an if', () async {
      await expectViolations(
        '''
void drain(List<int> items, int budget) {
  while (budget > 0) {
    do {
      for (final item in items) {
        switch (item) {
          case 0:
            try {
              if (budget.isEven) {
                print(item);
              }
            } finally {
              budget--;
            }
        }
      }
      budget--;
    } while (budget.isOdd);
  }
}
''',
        [at(1, 6, 'drain')],
        max: 5,
      );
    });

    test(
      'a function for a control-flow statement that has no braces',
      () async {
        await expectViolations(
          '''
int first(List<int> items) {
  for (final item in items)
    if (item > 0) return item;
  return 0;
}
''',
          [at(1, 5, 'first')],
          max: 1,
        );
      },
    );

    test('a function with one control-flow statement when the limit '
        'is 0, with a message that says one level', () async {
      await inAnalyzerHost(rule, (host) async {
        await host.assertViolations(
          '''
int clamp(int value) {
  if (value < 0) return 0;
  return value;
}
''',
          [at(1, 5, 'clamp')],
        );

        final diagnostic = host.violationsAmong(host.result.diagnostics).single;
        expect(
          diagnostic.message,
          'This function nests its control flow 1 level deep, which is over the limit of 0.',
        );
      }, parameters: const SetRuleParameters(values: {'max': 0}));
    });

    test('a method, a getter, a setter, an operator and a '
        'constructor that has a body, each at its name', () async {
      await expectViolations(
        '''
class Cart {
  Cart(this.count) {
    if (count < 0) count = 0;
  }

  Cart.copy(Cart? other) : count = 0 {
    if (other != null) count = other.count;
  }

  int count;

  int get twice {
    if (count < 0) return 0;
    return count * 2;
  }

  set half(int value) {
    if (value > 0) count = value * 2;
  }

  Cart operator +(Cart? other) {
    if (other == null) return this;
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
          at(26, 8, 'check'),
        ],
        max: 0,
      );
    });

    test('a local function at its name and a closure at its '
        'parameter list for their own statements, and not the '
        'function around them', () async {
      await expectViolations(
        '''
external void each(List<int> items, void Function(int item) visit);

void report(List<int> items, bool loud) {
  void line(int item) {
    if (loud) {
      if (item > 0) print(item);
    }
  }

  if (items.length > 1) {
    each(items, (item) {
      if (item != 0) {
        if (loud) line(item);
      }
    });
  }
}
''',
        [at(4, 8, 'line'), at(11, 17, '(item)')],
        max: 1,
      );
    });
  });

  group('max_nesting_depth does not report in the analyzer host', () {
    test('a function whose nesting depth equals the limit', () async {
      await expectViolations(
        '''
int count(List<List<int>> rows) {
  var found = 0;
  for (final row in rows) {
    for (final cell in row) {
      if (cell > 0) {
        found++;
      }
    }
  }
  return found;
}
''',
        const [],
        max: 3,
      );
    });

    test('a function whose nesting depth is under the limit', () async {
      await expectViolations(
        '''
int count(List<List<int>> rows) {
  var found = 0;
  for (final row in rows) {
    for (final cell in row) {
      if (cell > 0) {
        found++;
      }
    }
  }
  return found;
}
''',
        const [],
        max: 4,
      );
    });

    test('a function whose statements of every kind nest as deep as '
        'the limit', () async {
      await expectViolations(
        '''
void drain(List<int> items, int budget) {
  while (budget > 0) {
    do {
      for (final item in items) {
        switch (item) {
          case 0:
            try {
              if (budget.isEven) {
                print(item);
              }
            } finally {
              budget--;
            }
        }
      }
      budget--;
    } while (budget.isOdd);
  }
}
''',
        const [],
        max: 6,
      );
    });

    test('a function for the statements of a function declared '
        'inside it', () async {
      await expectViolations(
        '''
external void each(List<int> items, void Function(int item) visit);

void report(List<int> items) {
  if (items.length > 1) {
    each(items, (item) {
      if (item > 0) print(item);
    });
  }
}
''',
        const [],
        max: 1,
      );
    });

    test('a function for an else if, which is at the depth of the if '
        'it continues', () async {
      await expectViolations(
        '''
int grade(int score) {
  if (score > 90) {
    return 1;
  } else if (score > 70) {
    return 2;
  } else if (score > 50) {
    return 3;
  } else {
    return 4;
  }
}
''',
        const [],
        max: 1,
      );
    });

    test('a function for the cases of a switch, or for the catch '
        'clauses and the finally of a try, which are one level '
        'inside the statement', () async {
      await expectViolations(
        r'''
class Failure implements Exception {}

external int parse(String text);

String label(String text) {
  switch (text.length) {
    case 0:
      return 'empty';
    case 1:
      return 'one';
    default:
      break;
  }
  try {
    return 'number ${parse(text)}';
  } on Failure {
    return 'text';
  } catch (error) {
    return 'other';
  } finally {
    print(text);
  }
}
''',
        const [],
        max: 1,
      );
    });

    test('a function for a block of its own, an expression or an '
        'element of a collection literal', () async {
      await expectViolations(
        '''
List<String> names(List<int> items, bool all) {
  {
    print(items.length);
  }
  return [
    for (final item in items)
      if (all || item > 0)
        item.isEven ? switch (item) { 0 => 'zero', _ => 'even' } : 'odd',
  ];
}
''',
        const [],
        max: 0,
      );
    });

    test('any function when no limit is given', () async {
      await expectViolations(
        '''
void drain(List<int> items, int budget) {
  while (budget > 0) {
    do {
      for (final item in items) {
        switch (item) {
          case 0:
            try {
              if (budget.isEven) {
                print(item);
              }
            } finally {
              budget--;
            }
        }
      }
      budget--;
    } while (budget.isOdd);
  }
}
''',
        const [],
        max: null,
      );
    });
  });
}
