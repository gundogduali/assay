import 'package:assay/assay.dart';
import 'package:test/test.dart';

import '../support/rule_harness.dart';
import '../support/text_places.dart';

void main() {
  const rule = ReturnAtFunctionEnd();

  /// Asserts that the rule reports [source] exactly at the [occurrences]
  /// of `return;` in it, counted from the first.
  Future<void> expectReported(String source, List<int> occurrences) async {
    expect(await violationsOf(rule, source), [
      for (final occurrence in occurrences)
        isViolationOf(
          rule.name,
          rangeOfText(source, 'return;', occurrence: occurrence),
        ),
    ]);
  }

  group('return_at_function_end declares', () {
    test('that it is an advisory Dart rule whose lowest preset is '
        'recommended, with a fix and without rule parameters of its own', () {
      expect(rule.name, 'return_at_function_end');
      expect(rule.tier, Tier.advisory);
      expect(rule.scope, RuleScope.dart);
      expect(rule.lowestPreset, Preset.recommended);
      expect(rule.fix.description, 'Delete the return');
      expect(rule.parameterSchema.own, isEmpty);
    });

    test('a message and a how-to-fix text of one line each, and the address '
        'of its documentation page', () {
      expect(rule.message, isNot(contains('\n')));
      expect(rule.howToFix, isNot(contains('\n')));
      expect(rule.documentationAddress.pathSegments.last, rule.name);
    });
  });

  group('return_at_function_end reports', () {
    test('a return without a value at the end of a function, at the '
        'statement, with the message and the how-to-fix text of the '
        'rule', () async {
      const source = '''
void greet(String name) {
  print(name);
  return;
}
''';
      final violations = await violationsOf(rule, source);

      expect(violations, [
        isViolationOf(rule.name, rangeOfText(source, 'return;')),
      ]);
      expect(violations.single.message, rule.message);
      expect(violations.single.howToFix, rule.howToFix);
    });

    test('the last return of a method, a constructor, a function literal, '
        'an async function and a generator', () async {
      await expectReported(
        '''
class Greeter {
  Greeter() {
    print('made');
    return;
  }

  void greet() {
    print('hello');
    return;
  }
}

Future<void> later() async {
  await Future<void>.delayed(Duration.zero);
  return;
}

Iterable<int> numbers() sync* {
  yield 1;
  return;
}

void Function() shout = () {
  print('!');
  return;
};
''',
        [0, 1, 2, 3, 4],
      );
    });
  });

  group('return_at_function_end is silent for', () {
    test('a return that leaves early from an if, a loop or a try', () async {
      await expectReported('''
void show(List<int> values, bool ready) {
  if (!ready) {
    print('not ready');
    return;
  }
  for (final value in values) {
    print(value);
    return;
  }
  try {
    print(values.first);
    return;
  } on StateError {
    print('empty');
  }
}
''', []);
    });

    test('a return after a statement that always leaves, which the analyzer '
        'reports as dead code', () async {
      await expectReported('''
void stop() {
  print('stop');
  return;
  // ignore: dead_code
  return;
}
''', []);
    });

    test('a return with a value, and a return that is the only statement of '
        'the body', () async {
      await expectReported('''
int one() {
  print('one');
  return 1;
}

void nothing() {
  return;
}
''', []);
    });
  });

  group("the fix of return_at_function_end in assay's engine", () {
    test('deletes the statement with its line', () async {
      expect(
        await fixedSource(rule, '''
void greet(String name) {
  print(name);
  return;
}
'''),
        '''
void greet(String name) {
  print(name);
}
''',
      );
    });

    test('is not offered where a comment stands before the statement or '
        'after it on its line', () async {
      const source = '''
void greet(String name) {
  print(name);
  // Done.
  return;
}

void wave(String name) {
  print(name);
  return; // done
}
''';
      expect(await violationsOf(rule, source), hasLength(2));
      expect(await fixedSource(rule, source), source);
    });
  });
}
