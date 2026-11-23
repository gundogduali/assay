import 'package:assay/assay.dart';
import 'package:test/test.dart';

import '../support/analyzer_host.dart';

/// The analyzer-host tests of `no_equal_branches`. They state the same places
/// as the own-harness tests in `no_equal_branches_test.dart`; the two files
/// are kept in step.
void main() {
  const rule = NoEqualBranches();

  /// The range of [text], which starts at [line]:[column] and stays on that
  /// line.
  ViolationRange at(int line, int column, String text) => ViolationRange(
    startLine: line,
    startColumn: column,
    endLine: line,
    endColumn: column + text.length,
  );

  /// Asserts that the rule reports [source] at exactly [places].
  Future<void> expectViolations(String source, List<ViolationRange> places) =>
      inAnalyzerHost(rule, (host) => host.assertViolations(source, places));

  group('no_equal_branches reports in the analyzer host', () {
    test('an if/else whose two branches are identical, at the head of the '
        'if, with the message and the how-to-fix text of the rule', () async {
      await inAnalyzerHost(rule, (host) async {
        await host.assertViolations(
          '''
void run(bool ready) {
  if (ready) {
    print('start');
  } else {
    print('start');
  }
}
''',
          [at(2, 3, 'if (ready)')],
        );

        final diagnostic = host.violationsAmong(host.result.diagnostics).single;
        expect(diagnostic.message, rule.message);
        expect(diagnostic.correctionMessage, rule.howToFix);
      });
    });

    test('branches without braces, and branches that differ only in '
        'whitespace and comments', () async {
      await expectViolations(
        '''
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
''',
        [at(2, 3, 'if (wide)'), at(6, 3, 'if (verbose)')],
      );
    });

    test('an if/else whose branches hold nothing, or only comments', () async {
      await expectViolations(
        '''
void run(bool ready) {
  if (ready) {
  } else {}
  if (ready) {
    // Nothing to start.
  } else {
    // Nothing to stop.
  }
}
''',
        [at(2, 3, 'if (ready)'), at(4, 3, 'if (ready)')],
      );
    });

    test('an if/else-if chain whose every branch is identical, once, at its '
        'first if', () async {
      await expectViolations(
        '''
String label(int count) {
  if (count == 0) {
    return 'items';
  } else if (count == 1) {
    return 'items';
  } else {
    return 'items';
  }
}
''',
        [at(2, 3, 'if (count == 0)')],
      );
    });

    test('the end of an if/else-if chain, from the first if after which '
        'every branch is identical', () async {
      await expectViolations(
        '''
String label(int count) {
  if (count == 0) {
    return 'none';
  } else if (count == 1) {
    return 'items';
  } else {
    return 'items';
  }
}
''',
        [at(4, 10, 'if (count == 1)')],
      );
    });

    test('an if with a case that declares no variable, like any '
        'other', () async {
      await expectViolations(
        '''
void show(Object value) {
  if (value case int()) {
    print(value);
  } else {
    print(value);
  }
}
''',
        [at(2, 3, 'if (value case int())')],
      );
    });

    test('a conditional expression whose two expressions are identical, as '
        'a whole, an inner one too', () async {
      await expectViolations(
        '''
int width(bool wide) => wide ? 80 : 80;

String name(bool short, String first, String last) =>
    short ? first : (last.isEmpty ? first : first);
''',
        [
          at(1, 25, 'wide ? 80 : 80'),
          at(4, 22, 'last.isEmpty ? first : first'),
        ],
      );
    });

    test('a conditional expression over several lines, from its condition '
        'to the end of its last expression', () async {
      await expectViolations(
        '''
int height(bool tall) => tall
    ? 40
    : 40;
''',
        [
          const ViolationRange(
            startLine: 1,
            startColumn: 26,
            endLine: 3,
            endColumn: 9,
          ),
        ],
      );
    });

    test('identical branches under a condition that tests a variable they '
        'use, when every name means the same declaration in each, and '
        'branches that each declare the same variables', () async {
      await expectViolations(
        '''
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
''',
        [
          at(1, 30, 'value is int ? value.toString() : value.toString()'),
          at(4, 3, 'if (fast)'),
          at(
            19,
            51,
            'fast ? values.map((value) => value * 2).toList() : values.map((value) => value * 2).toList()',
          ),
        ],
      );
    });

    test('an if/else element of a collection whose two elements are '
        'identical', () async {
      await expectViolations(
        '''
List<String> tags(bool admin) => [
  'user',
  if (admin) 'staff' else 'staff',
];
''',
        [at(3, 3, 'if (admin)')],
      );
    });

    test('a condition that repeats an earlier one of its if/else-if chain, '
        'at each condition that repeats', () async {
      await expectViolations(
        '''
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
''',
        [at(6, 14, 'score > 90'), at(8, 14, 'score>90')],
      );
    });

    test('a repeated condition with a case, and one in a chain of if '
        'elements', () async {
      await expectViolations(
        '''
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
''',
        [at(6, 14, 'value case int()'), at(13, 57, 'admin')],
      );
    });

    test('a chain that has identical branches and a repeated condition, at '
        'both places', () async {
      await expectViolations(
        '''
String label(int count) {
  if (count == 0) {
    return 'items';
  } else if (count == 0) {
    return 'items';
  } else {
    return 'items';
  }
}
''',
        [at(2, 3, 'if (count == 0)'), at(4, 14, 'count == 0')],
      );
    });
  });

  group('no_equal_branches does not report in the analyzer host', () {
    test('an if without an else, a chain without a last else, or the same '
        'condition in two if statements that are not one chain', () async {
      await expectViolations('''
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
''', const []);
    });

    test('branches that differ in one token: a literal, an operator, a pair '
        'of braces, the kind of a quote, a pair of parentheses', () async {
      await expectViolations('''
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
''', const []);
    });

    test('a chain in which some branches are identical and the last else is '
        'not one of them, or the first if is not', () async {
      await expectViolations('''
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
''', const []);
    });

    test('a condition that differs from the earlier one in a token, or '
        'that stands inside a branch of the chain', () async {
      await expectViolations('''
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
''', const []);
    });

    test('an if whose case declares a variable that only its own branch '
        'sees', () async {
      await expectViolations('''
void show(Object value, int n) {
  if (value case int n) {
    print(n);
  } else {
    print(n);
  }
}
''', const []);
    });

    test('a switch whose cases are identical', () async {
      await expectViolations('''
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
''', const []);
    });

    test(
      'branches of the same tokens in which a name means another declaration '
      'in each, because the condition tests the type of a variable: a '
      'method and an operator of two extensions',
      () async {
        await expectViolations('''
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
''', const []);
      },
    );
  });
}
