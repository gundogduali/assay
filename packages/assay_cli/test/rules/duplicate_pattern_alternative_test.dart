import 'package:assay/assay.dart';
import 'package:test/test.dart';

import '../support/rule_harness.dart';

void main() {
  const rule = DuplicatePatternAlternative();

  /// A violation that covers [text], which starts at [line]:[column] and
  /// stays on that line.
  Matcher reportedAt(int line, int column, String text) => isViolationOf(
    'duplicate_pattern_alternative',
    ViolationRange(
      startLine: line,
      startColumn: column,
      endLine: line,
      endColumn: column + text.length,
    ),
  );

  group('duplicate_pattern_alternative declares', () {
    test('that it is an advisory Dart rule whose lowest preset is '
        'recommended, with a fix', () {
      expect(rule.name, 'duplicate_pattern_alternative');
      expect(rule.tier, Tier.advisory);
      expect(rule.scope, RuleScope.dart);
      expect(rule.lowestPreset, Preset.recommended);
      expect(rule.fix.description, 'Delete the repeated operand');
      expect(rule.parameterSchema.own, isEmpty);
    });

    test('a message and a how-to-fix text of one line each, and the address '
        'of its documentation page', () {
      expect(rule.message, isNot(contains('\n')));
      expect(rule.howToFix, isNot(contains('\n')));
      expect(rule.documentationAddress.pathSegments.last, rule.name);
    });
  });

  group('duplicate_pattern_alternative reports', () {
    test('an operand of || that repeats an earlier one, in a switch '
        'expression, with the message and the how-to-fix text of the '
        'rule', () async {
      final violations = await violationsOf(rule, '''
String size(int count) => switch (count) {
  1 || 2 || 1 => 'small',
  _ => 'large',
};
''');

      expect(violations, [reportedAt(2, 13, '1')]);
      expect(violations.single.message, rule.message);
      expect(violations.single.howToFix, rule.howToFix);
    });

    test('a repeated type, object and relational pattern, in a switch '
        'statement, an if-case and an && chain, each repetition', () async {
      final violations = await violationsOf(rule, '''
void run(Object value, int n) {
  switch (value) {
    case int() || String() || int():
      print('simple');
  }
  if (value case String(isEmpty: true) || String(isEmpty: true)) {
    print('empty');
  }
  if (n case > 0 && > 0) print('positive');
  if (n case 1 || 2 || 1 || 1) print('few');
}
''');

      expect(violations, [
        reportedAt(3, 31, 'int()'),
        reportedAt(6, 43, 'String(isEmpty: true)'),
        reportedAt(9, 21, '> 0'),
        reportedAt(10, 24, '1'),
        reportedAt(10, 29, '1'),
      ]);
    });
  });

  group('duplicate_pattern_alternative does not report', () {
    test(
      'operands that differ, the same operand in an || and an && chain '
      'kept apart, and a pattern in parentheses, which is one operand',
      () async {
        final violations = await violationsOf(rule, '''
void run(int n) {
  if (n case 1 || 2 || 3) print('few');
  if (n case (> 0 && < 9) || > 0) print('mixed');
  if (n case (1 || 2) || (1 || 3)) print('grouped');
}
''');

        expect(violations, isEmpty);
      },
    );

    test('an operand that declares a variable', () async {
      final violations = await violationsOf(rule, '''
void run(Object value) {
  if (value case [int x] || [int x]) print(x);
}
''');

      expect(violations, isEmpty);
    });

    test('two cases of a switch with the same pattern, which the analyzer '
        'reports as unreachable', () async {
      final violations = await violationsOf(rule, '''
String size(int count) => switch (count) {
  1 => 'one',
  1 => 'again',
  _ => 'more',
};
''');

      expect(violations, isEmpty);
    });
  });

  group("duplicate_pattern_alternative, in assay's engine,", () {
    test('is silenced by a suppression that names it by its name alone, '
        'with its justification', () async {
      final violations = await violationsOf(rule, '''
void run(int n) {
  // The list mirrors the table of the specification, repetitions and all.
  // ignore: duplicate_pattern_alternative
  if (n case 1 || 1) print('one');
  if (n case 2 || 2) print('two');
}
''');

      expect(violations, [reportedAt(5, 19, '2')]);
    });
  });

  group("the fix of duplicate_pattern_alternative in assay's engine", () {
    test('deletes each repeated operand with the operator before it', () async {
      expect(
        await fixedSource(rule, '''
void run(Object value, int n) {
  if (n case 1 || 2 || 1) print('few');
  if (value case int() && int()) print('int');
}
'''),
        '''
void run(Object value, int n) {
  if (n case 1 || 2) print('few');
  if (value case int()) print('int');
}
''',
      );
    });
  });
}
