import 'package:assay/assay.dart';
import 'package:test/test.dart';

import '../support/rule_harness.dart';

void main() {
  const rule = ConstantCondition();

  /// A violation that covers [text], which starts at [line]:[column] and
  /// stays on that line.
  Matcher reportedAt(int line, int column, String text) => isViolationOf(
    'constant_condition',
    ViolationRange(
      startLine: line,
      startColumn: column,
      endLine: line,
      endColumn: column + text.length,
    ),
  );

  group('constant_condition declares', () {
    test('that it is an advisory Dart rule whose lowest preset is '
        'recommended, with a fix', () {
      expect(rule.name, 'constant_condition');
      expect(rule.tier, Tier.advisory);
      expect(rule.scope, RuleScope.dart);
      expect(rule.lowestPreset, Preset.recommended);
      expect(rule.fix.description, 'Delete the literal that does nothing');
      expect(rule.parameterSchema.own, isEmpty);
    });

    test('a message and a how-to-fix text of one line each, and the address '
        'of its documentation page', () {
      expect(rule.message, isNot(contains('\n')));
      expect(rule.howToFix, isNot(contains('\n')));
      expect(rule.documentationAddress.pathSegments.last, rule.name);
    });
  });

  group('constant_condition reports', () {
    test('a literal that decides an operation whatever the value beside it '
        'is, at the literal, with the message and the how-to-fix text of the '
        'rule', () async {
      final violations = await violationsOf(rule, '''
bool run(bool ready) => ready && false;
''');

      expect(violations, [reportedAt(1, 34, 'false')]);
      expect(violations.single.message, rule.message);
      expect(violations.single.howToFix, rule.howToFix);
    });

    test('a literal that does nothing, on either side, and one that decides '
        'from the right, in parentheses as well', () async {
      final violations = await violationsOf(rule, '''
void run(bool ready, bool Function() check) {
  print(true && ready);
  print(false || check());
  print(ready || false);
  print(ready && true);
  print(ready || (true));
}
''');

      expect(violations, [
        reportedAt(2, 9, 'true'),
        reportedAt(3, 9, 'false'),
        reportedAt(4, 18, 'false'),
        reportedAt(5, 18, 'true'),
        reportedAt(6, 19, 'true'),
      ]);
    });

    test('a switch statement and a switch expression on a literal', () async {
      final violations = await violationsOf(rule, '''
String run() {
  switch (1) {
    case 1:
      print('one');
  }
  return switch ('a') {
    'a' => 'first',
    _ => 'other',
  };
}
''');

      expect(violations, [reportedAt(2, 11, '1'), reportedAt(6, 18, "'a'")]);
    });
  });

  group('constant_condition does not report', () {
    test('a literal on the left whose right operand never runs, which the '
        'analyzer reports as dead code', () async {
      final violations = await violationsOf(rule, '''
void run(bool ready) {
  print(false && ready);
  print(true || ready);
}
''');

      expect(violations, isEmpty);
    });

    test('an operation of literals only, which '
        'literal_only_boolean_expressions reports', () async {
      final violations = await violationsOf(rule, '''
void run() {
  print(true && false);
  print((1 == 1) || false);
}
''');

      expect(violations, isEmpty);
    });

    test('a constant that is no literal, and a switch on a record, a value '
        'or a constant', () async {
      final violations = await violationsOf(rule, '''
const verbose = bool.fromEnvironment('verbose');
const mode = 1;

void run(bool ready, int a, int b) {
  print(verbose && ready);
  switch ((a, b)) {
    case (1, 2):
      print('pair');
  }
  switch (a) {
    case 1:
      print('one');
  }
  switch (mode) {
    case 1:
      print('mode');
  }
}
''');

      expect(violations, isEmpty);
    });
  });

  group("constant_condition, in assay's engine,", () {
    test('is silenced by a suppression that names it by its name alone, '
        'with its justification', () async {
      final violations = await violationsOf(rule, '''
void run(bool ready) {
  // The check stays off until the service answers; the flag returns then.
  // ignore: constant_condition
  print(ready && false);
  print(ready && false);
}
''');

      expect(violations, [reportedAt(5, 18, 'false')]);
    });
  });

  group("the fix of constant_condition in assay's engine", () {
    test('deletes a literal that does nothing with its operator, keeping the '
        'other operand as written, and is not available for one that '
        'decides', () async {
      const source = '''
void run(bool ready, bool other) {
  print(true && ready);
  print((ready || other) || false);
  print(ready && (true));
  print(ready && false);
}
''';
      final violations = await violationsOf(rule, source);

      expect(violations.map((violation) => violation.fixAvailable), [
        isTrue,
        isTrue,
        isTrue,
        isFalse,
      ]);
      expect(await fixedSource(rule, source), '''
void run(bool ready, bool other) {
  print(ready);
  print((ready || other));
  print(ready);
  print(ready && false);
}
''');
    });
  });
}
