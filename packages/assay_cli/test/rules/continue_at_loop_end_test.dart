import 'package:assay/assay.dart';
import 'package:test/test.dart';

import '../support/rule_harness.dart';
import '../support/text_places.dart';

void main() {
  const rule = ContinueAtLoopEnd();

  /// Asserts that the rule reports [source] exactly at the [occurrences]
  /// of `continue;` in it, counted from the first, and at [labelled], the
  /// occurrences of `continue outer;`.
  Future<void> expectReported(
    String source,
    List<int> occurrences, {
    List<int> labelled = const [],
  }) async {
    expect(await violationsOf(rule, source), [
      for (final occurrence in occurrences)
        isViolationOf(
          rule.name,
          rangeOfText(source, 'continue;', occurrence: occurrence),
        ),
      for (final occurrence in labelled)
        isViolationOf(
          rule.name,
          rangeOfText(source, 'continue outer;', occurrence: occurrence),
        ),
    ]);
  }

  group('continue_at_loop_end declares', () {
    test('that it is an advisory Dart rule whose lowest preset is '
        'recommended, with a fix and without rule parameters of its own', () {
      expect(rule.name, 'continue_at_loop_end');
      expect(rule.tier, Tier.advisory);
      expect(rule.scope, RuleScope.dart);
      expect(rule.lowestPreset, Preset.recommended);
      expect(rule.fix.description, 'Delete the continue');
      expect(rule.parameterSchema.own, isEmpty);
    });

    test('a message and a how-to-fix text of one line each, and the address '
        'of its documentation page', () {
      expect(rule.message, isNot(contains('\n')));
      expect(rule.howToFix, isNot(contains('\n')));
      expect(rule.documentationAddress.pathSegments.last, rule.name);
    });
  });

  group('continue_at_loop_end reports', () {
    test('a continue that ends the body of a for-in loop, at the statement, '
        'with the message and the how-to-fix text of the rule', () async {
      const source = '''
void show(List<int> values) {
  for (final value in values) {
    print(value);
    continue;
  }
}
''';
      final violations = await violationsOf(rule, source);

      expect(violations, [
        isViolationOf(rule.name, rangeOfText(source, 'continue;')),
      ]);
      expect(violations.single.message, rule.message);
      expect(violations.single.howToFix, rule.howToFix);
    });

    test('the last continue of a for, a while and a do loop, and one whose '
        'label names its own loop', () async {
      await expectReported(
        '''
void count(int limit, bool Function() more) {
  for (var index = 0; index < limit; index++) {
    print(index);
    continue;
  }
  while (more()) {
    print('more');
    continue;
  }
  do {
    print('once');
    continue;
  } while (more());
  outer:
  for (var index = 0; index < limit; index++) {
    print(index);
    continue outer;
  }
}
''',
        [0, 1, 2],
        labelled: [0],
      );
    });
  });

  group('continue_at_loop_end is silent for', () {
    test('a continue that ends a block of an if or a case of a switch inside '
        'the body', () async {
      await expectReported('''
void show(List<int> values) {
  for (final value in values) {
    if (value.isEven) {
      print('even');
      continue;
    }
    switch (value) {
      case 1:
        print('one');
        continue;
    }
    print(value);
  }
}
''', []);
    });

    test('a continue with a label of an outer loop', () async {
      await expectReported('''
void grid(List<List<int>> rows) {
  outer:
  for (final row in rows) {
    for (final cell in row) {
      print(cell);
      continue outer;
    }
  }
}
''', []);
    });

    test('a continue that is the only statement of the body, and one before '
        'other statements', () async {
      await expectReported('''
void drain(bool Function() next) {
  while (next()) {
    continue;
  }
  for (var index = 0; index < 3; index++) {
    if (index == 1) continue;
    print(index);
  }
}
''', []);
    });
  });

  group("the fix of continue_at_loop_end in assay's engine", () {
    test('deletes the statement with its line', () async {
      expect(
        await fixedSource(rule, '''
void show(List<int> values) {
  for (final value in values) {
    print(value);
    continue;
  }
}
'''),
        '''
void show(List<int> values) {
  for (final value in values) {
    print(value);
  }
}
''',
      );
    });

    test('is not offered where a comment stands before the statement or '
        'after it on its line', () async {
      const source = '''
void show(List<int> values) {
  for (final value in values) {
    print(value);
    // On to the next value.
    continue;
  }
  for (final value in values) {
    print(value);
    continue; // on
  }
}
''';
      expect(await violationsOf(rule, source), hasLength(2));
      expect(await fixedSource(rule, source), source);
    });
  });
}
