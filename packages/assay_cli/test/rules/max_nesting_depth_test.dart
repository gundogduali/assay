import 'package:assay/assay.dart';
import 'package:assay_cli/assay_cli.dart';
import 'package:test/test.dart';

import '../support/rule_harness.dart';

void main() {
  const rule = MaxNestingDepth();

  /// A violation that covers [text], the name of a function or the
  /// parameter list of a closure, which starts at [line]:[column].
  Matcher reportedAt(int line, int column, String text) => isViolationOf(
    'max_nesting_depth',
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

  group('max_nesting_depth declares', () {
    test('that it is an advisory Dart rule', () {
      expect(rule.name, 'max_nesting_depth');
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
      expect(rule.documentationAddress.pathSegments.last, 'max_nesting_depth');
    });
  });

  group('max_nesting_depth reports', () {
    test('a function that nests its control flow deeper than the '
        'limit, at its name, with a message that names its nesting '
        'depth and the limit, and with the how-to-fix text of the '
        'rule', () async {
      final violations = await violationsOf(
        rule,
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
        parameters: {'max': 1},
      );

      expect(violations, [reportedAt(1, 5, 'count')]);
      expect(
        violations.single.message,
        'This function nests its control flow 3 levels deep, which is over the limit of 1.',
      );
      expect(violations.single.howToFix, rule.howToFix);
    });

    test('a function whose nesting depth is one over the limit', () async {
      final violations = await violationsUnder(2, '''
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
''');

      expect(violations, [reportedAt(1, 5, 'count')]);
    });

    test('a function for each kind of control-flow statement: a '
        'while, a do, a for, a switch, a try and an if', () async {
      final violations = await violationsUnder(5, '''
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
''');

      expect(violations, [reportedAt(1, 6, 'drain')]);
    });

    test(
      'a function for a control-flow statement that has no braces',
      () async {
        final violations = await violationsUnder(1, '''
int first(List<int> items) {
  for (final item in items)
    if (item > 0) return item;
  return 0;
}
''');

        expect(violations, [reportedAt(1, 5, 'first')]);
      },
    );

    test('a function with one control-flow statement when the limit '
        'is 0, with a message that says one level', () async {
      final violations = await violationsUnder(0, '''
int clamp(int value) {
  if (value < 0) return 0;
  return value;
}
''');

      expect(violations, [reportedAt(1, 5, 'clamp')]);
      expect(
        violations.single.message,
        'This function nests its control flow 1 level deep, which is over the limit of 0.',
      );
    });

    test('a method, a getter, a setter, an operator and a '
        'constructor that has a body, each at its name', () async {
      final violations = await violationsUnder(0, '''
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
''');

      expect(violations, [
        reportedAt(2, 3, 'Cart'),
        reportedAt(6, 3, 'Cart.copy'),
        reportedAt(12, 11, 'twice'),
        reportedAt(17, 7, 'half'),
        reportedAt(21, 17, '+'),
        reportedAt(26, 8, 'check'),
      ]);
    });

    test('a local function at its name and a closure at its '
        'parameter list for their own statements, and not the '
        'function around them', () async {
      final violations = await violationsUnder(1, '''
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
''');

      expect(violations, [
        reportedAt(4, 8, 'line'),
        reportedAt(11, 17, '(item)'),
      ]);
    });
  });

  group('max_nesting_depth does not report', () {
    test('a function whose nesting depth equals the limit', () async {
      final violations = await violationsUnder(3, '''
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
''');

      expect(violations, isEmpty);
    });

    test('a function whose nesting depth is under the limit', () async {
      final violations = await violationsUnder(4, '''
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
''');

      expect(violations, isEmpty);
    });

    test('a function whose statements of every kind nest as deep as '
        'the limit', () async {
      final violations = await violationsUnder(6, '''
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
''');

      expect(violations, isEmpty);
    });

    test('a function for the statements of a function declared '
        'inside it', () async {
      final violations = await violationsUnder(1, '''
external void each(List<int> items, void Function(int item) visit);

void report(List<int> items) {
  if (items.length > 1) {
    each(items, (item) {
      if (item > 0) print(item);
    });
  }
}
''');

      expect(violations, isEmpty);
    });

    test('a function for an else if, which is at the depth of the if '
        'it continues', () async {
      final violations = await violationsUnder(1, '''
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
''');

      expect(violations, isEmpty);
    });

    test('a function for the cases of a switch, or for the catch '
        'clauses and the finally of a try, which are one level '
        'inside the statement', () async {
      final violations = await violationsUnder(1, r'''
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
''');

      expect(violations, isEmpty);
    });

    test('a function for a block of its own, an expression or an '
        'element of a collection literal', () async {
      final violations = await violationsUnder(0, '''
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
''');

      expect(violations, isEmpty);
    });

    test('any function when no limit is given', () async {
      final violations = await violationsUnder(null, '''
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
''');

      expect(violations, isEmpty);
    });
  });
}
