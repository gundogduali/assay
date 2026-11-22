import 'package:assay/assay.dart';
import 'package:assay_cli/assay_cli.dart';
import 'package:test/test.dart';

import '../support/rule_harness.dart';

void main() {
  const rule = MaxCyclomaticComplexity();

  /// A violation that covers [text], the name of a function or the
  /// parameter list of a closure, which starts at [line]:[column].
  Matcher reportedAt(int line, int column, String text) => isViolationOf(
    'max_cyclomatic_complexity',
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

  group('max_cyclomatic_complexity declares', () {
    test('that it is an advisory Dart rule', () {
      expect(rule.name, 'max_cyclomatic_complexity');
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
        'max_cyclomatic_complexity',
      );
    });
  });

  group('max_cyclomatic_complexity reports', () {
    test('a function with a higher cyclomatic complexity than the '
        'limit, at its name, with a message that names its '
        'complexity and the limit, and with the how-to-fix text of '
        'the rule', () async {
      final violations = await violationsOf(
        rule,
        '''
int grade(int score) {
  if (score > 90) return 1;
  if (score > 70) return 2;
  if (score > 50) return 3;
  return 4;
}
''',
        parameters: {'max': 2},
      );

      expect(violations, [reportedAt(1, 5, 'grade')]);
      expect(
        violations.single.message,
        'This function has a cyclomatic complexity of 4, which is over the limit of 2.',
      );
      expect(violations.single.howToFix, rule.howToFix);
    });

    test('a function whose complexity is one over the limit', () async {
      final violations = await violationsUnder(3, '''
int grade(int score) {
  if (score > 90) return 1;
  if (score > 70) return 2;
  if (score > 50) return 3;
  return 4;
}
''');

      expect(violations, [reportedAt(1, 5, 'grade')]);
    });

    test('a function for each kind of branch point: an if, a loop, a '
        'case, a catch clause, a conditional expression, a &&, a || '
        'and a ??', () async {
      final violations = await violationsUnder(8, '''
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
''');

      expect(violations, [reportedAt(1, 5, 'weigh')]);
    });

    test('a method, a getter, a setter, an operator and a '
        'constructor that has a body, each at its name', () async {
      final violations = await violationsUnder(1, '''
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
''');

      expect(violations, [
        reportedAt(2, 3, 'Cart'),
        reportedAt(6, 3, 'Cart.copy'),
        reportedAt(12, 11, 'twice'),
        reportedAt(14, 7, 'half'),
        reportedAt(18, 17, '+'),
        reportedAt(20, 8, 'check'),
      ]);
    });

    test('a local function at its name and a closure at its '
        'parameter list for their own branch points, and not the '
        'function around them', () async {
      final violations = await violationsUnder(1, '''
external List<int> where(List<int> items, bool Function(int item) wanted);

List<int> select(List<int> items, int low, int high) {
  bool inside(int item) {
    if (item < low) return false;
    return item <= high;
  }

  return where(items, (item) => item.isEven && inside(item));
}
''');

      expect(violations, [
        reportedAt(4, 8, 'inside'),
        reportedAt(9, 23, '(item)'),
      ]);
    });
  });

  group('max_cyclomatic_complexity does not report', () {
    test('a function whose complexity equals the limit', () async {
      final violations = await violationsUnder(4, '''
int grade(int score) {
  if (score > 90) return 1;
  if (score > 70) return 2;
  if (score > 50) return 3;
  return 4;
}
''');

      expect(violations, isEmpty);
    });

    test('a function whose complexity is under the limit', () async {
      final violations = await violationsUnder(5, '''
int grade(int score) {
  if (score > 90) return 1;
  if (score > 70) return 2;
  if (score > 50) return 3;
  return 4;
}
''');

      expect(violations, isEmpty);
    });

    test('a function whose branch points of every kind add up to the '
        'limit', () async {
      final violations = await violationsUnder(9, '''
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
''');

      expect(violations, isEmpty);
    });

    test('a function for the branch points of the functions declared '
        'inside it', () async {
      final violations = await violationsUnder(3, '''
external void each(List<int> items, void Function(int item) visit);

void report(List<int> items, bool loud) {
  each(items, (item) {
    if (item > 0 && loud) print(item);
  });
  each(items, (item) {
    if (item < 0 || loud) print(-item);
  });
}
''');

      expect(violations, isEmpty);
    });

    test('a function for an else, a default, a case that is only a '
        'wildcard and a finally', () async {
      final violations = await violationsUnder(4, '''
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
''');

      expect(violations, isEmpty);
    });

    test('a function for an operator that is no branch point: ??=, '
        '?. and !', () async {
      final violations = await violationsUnder(2, '''
int length(String? text, int? fallback, bool exact) {
  fallback ??= 0;
  final measured = text?.length;
  return !exact ? fallback : measured!;
}
''');

      expect(violations, isEmpty);
    });

    test('any function when no limit is given', () async {
      final violations = await violationsUnder(null, '''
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
''');

      expect(violations, isEmpty);
    });
  });
}
