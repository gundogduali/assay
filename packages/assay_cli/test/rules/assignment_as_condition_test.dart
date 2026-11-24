import 'package:assay/assay.dart';
import 'package:test/test.dart';

import '../support/rule_harness.dart';

void main() {
  const rule = AssignmentAsCondition();

  /// A violation that covers [text], which starts at [line]:[column] and
  /// stays on that line.
  Matcher reportedAt(int line, int column, String text) => isViolationOf(
    'assignment_as_condition',
    ViolationRange(
      startLine: line,
      startColumn: column,
      endLine: line,
      endColumn: column + text.length,
    ),
  );

  group('assignment_as_condition declares', () {
    test('that it is a blocking Dart rule whose lowest preset is '
        'recommended, with no fix', () {
      expect(rule.name, 'assignment_as_condition');
      expect(rule.tier, Tier.blocking);
      expect(rule.scope, RuleScope.dart);
      expect(rule.lowestPreset, Preset.recommended);
      expect(rule.fix, isNull);
      expect(rule.parameterSchema.own, isEmpty);
    });

    test('a message and a how-to-fix text of one line each, and the address '
        'of its documentation page', () {
      expect(rule.message, isNot(contains('\n')));
      expect(rule.howToFix, isNot(contains('\n')));
      expect(rule.documentationAddress.pathSegments.last, rule.name);
    });
  });

  group('assignment_as_condition reports', () {
    test('an if whose condition assigns a bool, at the assignment, with the '
        'message and the how-to-fix text of the rule', () async {
      final violations = await violationsOf(rule, '''
void run(bool done) {
  if (done = true) print('done');
}
''');

      expect(violations, [reportedAt(2, 7, 'done = true')]);
      expect(violations.single.message, rule.message);
      expect(violations.single.howToFix, rule.howToFix);
    });

    test('the condition of a while, a do, a for, a conditional expression, '
        'an assert and an if element, in parentheses as well', () async {
      final violations = await violationsOf(rule, '''
bool next() => false;

void run(bool more, bool ready) {
  while (more = next()) {}
  do {} while ((more = false));
  for (; ready = next();) {}
  print((ready = true) ? 1 : 2);
  assert(ready = true);
  print([if (more = ready) 1]);
}
''');

      expect(violations, [
        reportedAt(4, 10, 'more = next()'),
        reportedAt(5, 17, 'more = false'),
        reportedAt(6, 10, 'ready = next()'),
        reportedAt(7, 10, 'ready = true'),
        reportedAt(8, 10, 'ready = true'),
        reportedAt(9, 14, 'more = ready'),
      ]);
    });
  });

  group('assignment_as_condition does not report', () {
    test('an assignment inside a comparison, as in the loop that reads '
        'lines until there are none', () async {
      final violations = await violationsOf(rule, '''
String? readLine() => null;

void run() {
  String? line;
  while ((line = readLine()) != null) {
    print(line);
  }
}
''');

      expect(violations, isEmpty);
    });

    test('a compound assignment, a comparison, and an assignment that is '
        'an operand of a condition', () async {
      final violations = await violationsOf(rule, '''
void run(bool? cached, bool done, bool ready) {
  if (cached ??= true) print('cached');
  if (done == true) print('done');
  if (ready && (done = ready)) print('both');
}
''');

      expect(violations, isEmpty);
    });

    test('an assignment that is not the condition: the body of a loop, an '
        'argument, a case of an if', () async {
      final violations = await violationsOf(rule, '''
void run(bool done, Object value) {
  for (var i = 0; i < 3; i = i + 1) {}
  print(done = true);
  if (value case bool flag when flag) print(flag);
}
''');

      expect(violations, isEmpty);
    });
  });

  group("assignment_as_condition, in assay's engine,", () {
    test('is silenced by a suppression that names it by its name alone, '
        'with its justification', () async {
      final violations = await violationsOf(rule, '''
bool next() => false;

void run(bool more) {
  // The flag is kept for the next round and is the condition itself.
  // ignore: assignment_as_condition
  while (more = next()) {}
  while (more = next()) {}
}
''');

      expect(violations, [reportedAt(7, 10, 'more = next()')]);
    });
  });
}
