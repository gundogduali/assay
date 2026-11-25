import 'package:assay/assay.dart';
import 'package:test/test.dart';

import '../support/rule_harness.dart';
import '../support/text_places.dart';

void main() {
  const rule = ElseAfterLeavingBranch();

  /// Asserts that the rule reports [source] exactly at the [occurrences]
  /// of `else` in it, counted from the first.
  Future<void> expectReported(String source, List<int> occurrences) async {
    expect(await violationsOf(rule, source), [
      for (final occurrence in occurrences)
        isViolationOf(
          rule.name,
          rangeOfText(source, 'else', occurrence: occurrence),
        ),
    ]);
  }

  group('else_after_leaving_branch declares', () {
    test('that it is an advisory Dart rule whose lowest preset is strict, '
        'with a fix and without rule parameters of its own', () {
      expect(rule.name, 'else_after_leaving_branch');
      expect(rule.tier, Tier.advisory);
      expect(rule.scope, RuleScope.dart);
      expect(rule.lowestPreset, Preset.strict);
      expect(rule.fix.description, 'Lift the code of the else out');
      expect(rule.parameterSchema.own, isEmpty);
    });

    test('a message and a how-to-fix text of one line each, and the address '
        'of its documentation page', () {
      expect(rule.message, isNot(contains('\n')));
      expect(rule.howToFix, isNot(contains('\n')));
      expect(rule.documentationAddress.pathSegments.last, rule.name);
    });
  });

  group('else_after_leaving_branch reports', () {
    test('the else after a branch that returns, at the else, with the '
        'message and the how-to-fix text of the rule', () async {
      const source = '''
int sign(int value) {
  if (value < 0) {
    return -1;
  } else {
    print(value);
  }
  return 1;
}
''';
      final violations = await violationsOf(rule, source);

      expect(violations, [
        isViolationOf(rule.name, rangeOfText(source, 'else')),
      ]);
      expect(violations.single.message, rule.message);
      expect(violations.single.howToFix, rule.howToFix);
    });

    test('the else after a throw, a rethrow, a break, a continue, a call '
        'that returns Never, a leaving statement before others and an if '
        'whose branches both leave', () async {
      await expectReported(
        '''
import 'dart:io';

void run(List<int> values, bool stop) {
  for (final value in values) {
    if (value == 0) {
      throw ArgumentError.value(value);
    } else {
      print(value);
    }
    if (value == 1) {
      break;
    } else {
      print('one');
    }
    if (value == 2) continue;
    else print('two');
    if (stop) {
      exit(1);
    } else {
      print('go');
    }
    if (value == 3) {
      return;
      // ignore: dead_code
      print('never');
    } else {
      print('three');
    }
    if (value == 4) {
      if (stop) {
        return;
      } else {
        throw StateError('four');
      }
    } else {
      print('four');
    }
  }
  try {
    print(values);
  } on StateError {
    if (stop) {
      rethrow;
    } else {
      print('kept');
    }
  }
}
''',
        [0, 1, 2, 3, 4, 6, 7],
      );
    });
  });

  group('else_after_leaving_branch is silent for', () {
    test('a branch that returns in a try whose catch goes on, and one that '
        'may complete', () async {
      await expectReported('''
int parse(String text, bool loud) {
  if (text.isNotEmpty) {
    try {
      return int.parse(text);
    } on FormatException {
      print('not a number');
    }
  } else {
    print('empty');
  }
  if (loud) {
    print(text);
  } else {
    return 0;
  }
  return -1;
}
''', []);
    });

    test('an else that always leaves as well, a choice between two ways '
        'out', () async {
      await expectReported('''
int sign(int value) {
  if (value < 0) {
    return -1;
  } else {
    print(value);
    return 1;
  }
}

void check(bool ready) {
  if (ready) {
    return;
  } else {
    throw StateError('not ready');
  }
}
''', []);
    });

    test('an else if, an if that is itself an else, and an empty else, which '
        'empty_block reports', () async {
      await expectReported('''
int sign(int value) {
  if (value < 0) {
    return -1;
  } else if (value > 0) {
    return 1;
  } else {
    print('zero');
  }
  if (value == 7) {
    return 7;
  } else {}
  return 0;
}
''', []);
    });

    test('a jump with a label, which may land right after the if, and an '
        'if that is not among the statements of a block', () async {
      await expectReported('''
void run(List<int> values) {
  found:
  {
    for (final value in values) {
      if (value == 0) {
        break found;
      } else {
        print(value);
      }
    }
  }
  for (final value in values)
    if (value == 1)
      return;
    else
      print(value);
}
''', []);
    });
  });

  group("the fix of else_after_leaving_branch in assay's engine", () {
    test('lifts the statements of the else out after the if, one level less '
        'deep, with their comments and blank lines', () async {
      expect(
        await fixedSource(rule, '''
int sign(int value) {
  if (value < 0) {
    return -1;
  } else {
    // Not negative.
    print(value);

    print('done');
  }
  return 1;
}
'''),
        '''
int sign(int value) {
  if (value < 0) {
    return -1;
  }
  // Not negative.
  print(value);

  print('done');
  return 1;
}
''',
      );
    });

    test(
      'lifts a statement that is no block out on a line of its own',
      () async {
        expect(
          await fixedSource(rule, '''
void run(int value) {
  if (value == 0) return;
  else print(value);
}
'''),
          '''
void run(int value) {
  if (value == 0) return;
  print(value);
}
''',
        );
      },
    );

    test('is not offered where the else declares a name, holds a string '
        'that spans lines, or a comment stands before its block', () async {
      const source = """
void run(int value) {
  if (value == 0) {
    return;
  } else {
    final half = value ~/ 2;
    print(half);
  }
  if (value == 1) {
    return;
  } else {
    print('''
one''');
  }
  if (value == 2) {
    return;
  } else /* the rest */ {
    print(value);
  }
}
""";
      expect(await violationsOf(rule, source), hasLength(3));
      expect(await fixedSource(rule, source), source);
    });
  });
}
