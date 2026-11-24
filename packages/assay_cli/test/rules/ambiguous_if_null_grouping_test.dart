import 'package:assay/assay.dart';
import 'package:test/test.dart';

import '../support/rule_harness.dart';

void main() {
  const rule = AmbiguousIfNullGrouping();

  /// A violation that covers [text], which starts at [line]:[column] and
  /// stays on that line.
  Matcher reportedAt(int line, int column, String text) => isViolationOf(
    'ambiguous_if_null_grouping',
    ViolationRange(
      startLine: line,
      startColumn: column,
      endLine: line,
      endColumn: column + text.length,
    ),
  );

  group('ambiguous_if_null_grouping declares', () {
    test('that it is an advisory Dart rule whose lowest preset is strict, '
        'with a fix', () {
      expect(rule.name, 'ambiguous_if_null_grouping');
      expect(rule.tier, Tier.advisory);
      expect(rule.scope, RuleScope.dart);
      expect(rule.lowestPreset, Preset.strict);
      expect(
        rule.fix.description,
        'Write the parentheses of the grouping in effect',
      );
      expect(rule.parameterSchema.own, isEmpty);
    });

    test('a message and a how-to-fix text of one line each, and the address '
        'of its documentation page', () {
      expect(rule.message, isNot(contains('\n')));
      expect(rule.howToFix, isNot(contains('\n')));
      expect(rule.documentationAddress.pathSegments.last, rule.name);
    });
  });

  group('ambiguous_if_null_grouping reports', () {
    test('a cascade on a ?? without parentheses, at the ??, with the message '
        'and the how-to-fix text of the rule', () async {
      final violations = await violationsOf(rule, '''
List<int> run(List<int>? cached) => cached ?? <int>[]..add(1);
''');

      expect(violations, [reportedAt(1, 37, 'cached ?? <int>[]')]);
      expect(violations.single.message, rule.message);
      expect(violations.single.howToFix, rule.howToFix);
    });

    test('an arithmetic, a shift and a bitwise operator in the right '
        'operand of ??', () async {
      final violations = await violationsOf(rule, '''
void run(int? count, int bits, String? text) {
  print(count ?? bits * 2);
  print(count ?? bits << 1);
  print(count ?? bits | 1);
  print(text ?? 'a' + 'b');
}
''');

      expect(violations, [
        reportedAt(2, 9, 'count ?? bits * 2'),
        reportedAt(3, 9, 'count ?? bits << 1'),
        reportedAt(4, 9, 'count ?? bits | 1'),
        reportedAt(5, 9, "text ?? 'a' + 'b'"),
      ]);
    });
  });

  group('ambiguous_if_null_grouping does not report', () {
    test('a chain of ??, operands in parentheses, an operator on the left '
        'of ??, and a comparison, a logical operator, is and as on the '
        'right, which give another kind of value', () async {
      final violations = await violationsOf(rule, '''
void run(int? a, int? b, int c, List<int>? cached, bool? flag, Object? o) {
  print(flag ?? c == 1);
  print(flag ?? c > 1 && c < 9);
  print(flag ?? o is int);
  print(o ?? a as Object);
  print(a ?? b ?? c);
  print(a ?? (c + 1));
  print((a ?? c) + 1);
  print((cached ?? <int>[])..add(1));
  print(cached ?? (<int>[]..add(1)));
}
''');

      expect(violations, isEmpty);
    });
  });

  group("ambiguous_if_null_grouping, in assay's engine,", () {
    test('is silenced by a suppression that names it by its name alone, '
        'with its justification', () async {
      final violations = await violationsOf(rule, '''
void run(int? count) {
  // The fallback is one more than none, as the format counts from one.
  // ignore: ambiguous_if_null_grouping
  print(count ?? 0 + 1);
  print(count ?? 0 + 1);
}
''');

      expect(violations, [reportedAt(5, 9, 'count ?? 0 + 1')]);
    });
  });

  group("the fix of ambiguous_if_null_grouping in assay's engine", () {
    test('writes the parentheses of the grouping in effect, which changes '
        'nothing of what runs', () async {
      expect(
        await fixedSource(rule, '''
List<int> run(int? count, List<int>? cached) {
  print(count ?? 0 + 1);
  return cached ?? <int>[]..add(1);
}
'''),
        '''
List<int> run(int? count, List<int>? cached) {
  print(count ?? (0 + 1));
  return (cached ?? <int>[])..add(1);
}
''',
      );
    });
  });
}
