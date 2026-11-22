import 'package:assay/assay.dart';
import 'package:test/test.dart';

import '../support/rule_harness.dart';

void main() {
  const rule = NoEqualBranches();

  /// A violation that covers [text], which starts at [line]:[column] and
  /// stays on that line.
  Matcher reportedAt(int line, int column, String text) => isViolationOf(
    'no_equal_branches',
    ViolationRange(
      startLine: line,
      startColumn: column,
      endLine: line,
      endColumn: column + text.length,
    ),
  );

  group('no_equal_branches declares', () {
    test('that it is a blocking Dart rule', () {
      expect(rule.name, 'no_equal_branches');
      expect(rule.tier, Tier.blocking);
      expect(rule.scope, RuleScope.dart);
    });

    test('no rule parameters beyond the common two', () {
      expect(rule.parameterSchema.own, isEmpty);
      expect(
        rule.parameterSchema.parameters.map((parameter) => parameter.name),
        ['enabled', 'exclude'],
      );
    });

    test('a message and a how-to-fix text of one line each', () {
      expect(rule.message, isNotEmpty);
      expect(rule.message, isNot(contains('\n')));
      expect(rule.howToFix, isNotEmpty);
      expect(rule.howToFix, isNot(contains('\n')));
    });

    test('the address of its documentation page', () {
      expect(rule.documentationAddress.pathSegments.last, 'no_equal_branches');
    });
  });

  group('no_equal_branches reports', () {
    test('an if/else whose two branches are identical, at the head of the '
        'if, with the message and the how-to-fix text of the rule', () async {
      final violations = await violationsOf(rule, '''
void run(bool ready) {
  if (ready) {
    print('start');
  } else {
    print('start');
  }
}
''');

      expect(violations, [reportedAt(2, 3, 'if (ready)')]);
      expect(violations.single.message, rule.message);
      expect(violations.single.howToFix, rule.howToFix);
    });

    test('branches without braces, and branches that differ only in '
        'whitespace and comments', () async {
      final violations = await violationsOf(rule, '''
int size(bool wide) {
  if (wide) return 4; else return 4;
}

void log(bool verbose, String line) {
  if (verbose) {
    // Print the whole line.
    print( line );
  } else {
    print(line); // Print it shortened, one day.
  }
}
''');

      expect(violations, [
        reportedAt(2, 3, 'if (wide)'),
        reportedAt(6, 3, 'if (verbose)'),
      ]);
    });

    test('an if/else whose branches hold nothing, or only comments', () async {
      final violations = await violationsOf(rule, '''
void run(bool ready) {
  if (ready) {
  } else {}
  if (ready) {
    // Nothing to start.
  } else {
    // Nothing to stop.
  }
}
''');

      expect(violations, [
        reportedAt(2, 3, 'if (ready)'),
        reportedAt(4, 3, 'if (ready)'),
      ]);
    });

    test('an if/else-if chain whose every branch is identical, once, at its '
        'first if', () async {
      final violations = await violationsOf(rule, '''
String label(int count) {
  if (count == 0) {
    return 'items';
  } else if (count == 1) {
    return 'items';
  } else {
    return 'items';
  }
}
''');

      expect(violations, [reportedAt(2, 3, 'if (count == 0)')]);
    });

    test('the end of an if/else-if chain, from the first if after which '
        'every branch is identical', () async {
      final violations = await violationsOf(rule, '''
String label(int count) {
  if (count == 0) {
    return 'none';
  } else if (count == 1) {
    return 'items';
  } else {
    return 'items';
  }
}
''');

      expect(violations, [reportedAt(4, 10, 'if (count == 1)')]);
    });

    test('an if with a case that declares no variable, like any '
        'other', () async {
      final violations = await violationsOf(rule, '''
void show(Object value) {
  if (value case int()) {
    print(value);
  } else {
    print(value);
  }
}
''');

      expect(violations, [reportedAt(2, 3, 'if (value case int())')]);
    });

    test('a conditional expression whose two expressions are identical, as '
        'a whole, an inner one too', () async {
      final violations = await violationsOf(rule, '''
int width(bool wide) => wide ? 80 : 80;

String name(bool short, String first, String last) =>
    short ? first : (last.isEmpty ? first : first);
''');

      expect(violations, [
        reportedAt(1, 25, 'wide ? 80 : 80'),
        reportedAt(4, 22, 'last.isEmpty ? first : first'),
      ]);
    });

    test('a conditional expression over several lines, from its condition '
        'to the end of its last expression', () async {
      final violations = await violationsOf(rule, '''
int height(bool tall) => tall
    ? 40
    : 40;
''');

      expect(violations, [
        isViolationOf(
          'no_equal_branches',
          const ViolationRange(
            startLine: 1,
            startColumn: 26,
            endLine: 3,
            endColumn: 9,
          ),
        ),
      ]);
    });

    test('identical branches under a condition that tests a variable they '
        'use, when every name means the same declaration in each, and '
        'branches that each declare the same variables', () async {
      final violations = await violationsOf(rule, '''
String text(Object value) => value is int ? value.toString() : value.toString();

int total(List<int> values, bool fast) {
  if (fast) {
    var sum = 0;
    for (final value in values) {
      sum += value;
    }
    return sum;
  } else {
    var sum = 0;
    for (final value in values) {
      sum += value;
    }
    return sum;
  }
}

List<int> doubled(List<int> values, bool fast) => fast ? values.map((value) => value * 2).toList() : values.map((value) => value * 2).toList();
''');

      expect(violations, [
        reportedAt(1, 30, 'value is int ? value.toString() : value.toString()'),
        reportedAt(4, 3, 'if (fast)'),
        reportedAt(
          19,
          51,
          'fast ? values.map((value) => value * 2).toList() : values.map((value) => value * 2).toList()',
        ),
      ]);
    });

    test('an if/else element of a collection whose two elements are '
        'identical', () async {
      final violations = await violationsOf(rule, '''
List<String> tags(bool admin) => [
  'user',
  if (admin) 'staff' else 'staff',
];
''');

      expect(violations, [reportedAt(3, 3, 'if (admin)')]);
    });

    test('a condition that repeats an earlier one of its if/else-if chain, '
        'at each condition that repeats', () async {
      final violations = await violationsOf(rule, '''
String grade(int score) {
  if (score > 90) {
    return 'A';
  } else if (score > 70) {
    return 'B';
  } else if (score > 90) {
    return 'C';
  } else if (score>90) {
    return 'D';
  }
  return 'E';
}
''');

      expect(violations, [
        reportedAt(6, 14, 'score > 90'),
        reportedAt(8, 14, 'score>90'),
      ]);
    });

    test('a repeated condition with a case, and one in a chain of if '
        'elements', () async {
      final violations = await violationsOf(rule, '''
String kind(Object value) {
  if (value case int()) {
    return 'whole';
  } else if (value case String()) {
    return 'text';
  } else if (value case int()) {
    return 'number';
  }
  return 'other';
}

List<String> tags(bool admin, bool guest) => [
  if (admin) 'staff' else if (guest) 'visitor' else if (admin) 'owner',
];
''');

      expect(violations, [
        reportedAt(6, 14, 'value case int()'),
        reportedAt(13, 57, 'admin'),
      ]);
    });

    test('a chain that has identical branches and a repeated condition, at '
        'both places', () async {
      final violations = await violationsOf(rule, '''
String label(int count) {
  if (count == 0) {
    return 'items';
  } else if (count == 0) {
    return 'items';
  } else {
    return 'items';
  }
}
''');

      expect(violations, [
        reportedAt(2, 3, 'if (count == 0)'),
        reportedAt(4, 14, 'count == 0'),
      ]);
    });
  });

  group('no_equal_branches does not report', () {
    test('an if without an else, a chain without a last else, or the same '
        'condition in two if statements that are not one chain', () async {
      final violations = await violationsOf(rule, '''
void run(bool ready, bool forced) {
  if (ready) {
    print('start');
  }
  if (ready) {
    print('start');
  } else if (forced) {
    print('start');
  }
}
''');

      expect(violations, isEmpty);
    });

    test('branches that differ in one token: a literal, an operator, a pair '
        'of braces, the kind of a quote, a pair of parentheses', () async {
      final violations = await violationsOf(rule, '''
void run(bool ready) {
  if (ready) {
    print('start');
  } else {
    print('stop');
  }
  if (ready) {
    print(1 + 2);
  } else {
    print(1 - 2);
  }
  if (ready) {
    print('start');
  } else print('start');
  if (ready) {
    print('start');
  } else {
    print("start");
  }
}

int width(bool wide) => wide ? 80 : (80);
''');

      expect(violations, isEmpty);
    });

    test('a chain in which some branches are identical and the last else is '
        'not one of them, or the first if is not', () async {
      final violations = await violationsOf(rule, '''
String size(int count) {
  if (count == 0) {
    return 'small';
  } else if (count == 1) {
    return 'small';
  } else {
    return 'large';
  }
}

String label(int count) {
  if (count == 0) {
    return 'items';
  } else if (count == 1) {
    return 'item';
  } else {
    return 'items';
  }
}
''');

      expect(violations, isEmpty);
    });

    test('a condition that differs from the earlier one in a token, or '
        'that stands inside a branch of the chain', () async {
      final violations = await violationsOf(rule, '''
String grade(int score) {
  if (score > 90) {
    return 'A';
  } else if (score > 70) {
    if (score > 90) return 'never';
    return 'B';
  } else if ((score > 90)) {
    return 'C';
  } else if (score >= 90) {
    return 'D';
  } else {
    if (score > 90) {
      return 'E';
    }
  }
  return 'F';
}
''');

      expect(violations, isEmpty);
    });

    test('an if whose case declares a variable that only its own branch '
        'sees', () async {
      final violations = await violationsOf(rule, '''
void show(Object value, int n) {
  if (value case int n) {
    print(n);
  } else {
    print(n);
  }
}
''');

      expect(violations, isEmpty);
    });

    test('a switch whose cases are identical', () async {
      final violations = await violationsOf(rule, '''
String label(int count) => switch (count) {
  0 => 'items',
  _ => 'items',
};

String name(int count) {
  switch (count) {
    case 0:
      return 'items';
    default:
      return 'items';
  }
}
''');

      expect(violations, isEmpty);
    });

    test(
      'branches of the same tokens in which a name means another declaration '
      'in each, because the condition tests the type of a variable: a '
      'method and an operator of two extensions',
      () async {
        final violations = await violationsOf(rule, '''
extension on Object {
  String describe() => 'object';

  String operator [](int index) => 'object';
}

extension on int {
  String describe() => 'int';

  String operator [](int index) => 'int';
}

String label(Object value) => value is int ? value.describe() : value.describe();

String mark(Object value) => value is int ? value[0] : value[0];

String labelOf(Object value) {
  if (value is int) {
    return value.describe();
  } else {
    return value.describe();
  }
}
''');

        expect(violations, isEmpty);
      },
    );
  });

  group("no_equal_branches, in assay's engine,", () {
    test('is silenced by a justified suppression directly above the line '
        'the violation starts on', () async {
      final violations = await violationsOf(rule, '''
void run(bool ready) {
  // Both ways start for now; the slow start lands with the next release.
  // ignore: assay/no_equal_branches
  if (ready) {
    print('start');
  } else {
    print('start');
  }
  if (ready) {
    print('stop');
  } else {
    print('stop');
  }
}
''');

      expect(violations, [reportedAt(9, 3, 'if (ready)')]);
    });
  });
}
