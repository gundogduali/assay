import 'package:assay/assay.dart';
import 'package:test/test.dart';

import '../support/rule_harness.dart';

void main() {
  const rule = AvoidNonNullAssertion();

  Matcher reportedAt(int line, int column) => isViolationOf(
    'avoid_non_null_assertion',
    startLine: line,
    startColumn: column,
    endLine: line,
    endColumn: column + 1,
  );

  group('avoid_non_null_assertion declares', () {
    test('that it is a blocking Dart rule', () {
      expect(rule.name, 'avoid_non_null_assertion');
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
  });

  group('avoid_non_null_assertion reports', () {
    test('a null assertion on a variable', () async {
      final violations = await violationsOf(rule, '''
int length(String? text) {
  return text!.length;
}
''');

      expect(violations, [reportedAt(2, 14)]);
    });

    test('the operator itself, with the message and the how-to-fix '
        'text of the rule', () async {
      final violations = await violationsOf(rule, '''
String same(String? text) => text!;
''');

      expect(violations, [reportedAt(1, 34)]);
      expect(violations.single.message, rule.message);
      expect(violations.single.howToFix, rule.howToFix);
    });

    test('a null assertion before an index, a call and a cascade', () async {
      final violations = await violationsOf(rule, '''
int first(List<int>? numbers) => numbers![0];

int run(int Function()? callback) => callback!();

void fill(List<int>? numbers) {
  numbers!..add(1);
}
''');

      expect(violations, [
        reportedAt(1, 41),
        reportedAt(3, 46),
        reportedAt(6, 10),
      ]);
    });

    test('a null assertion on the result of a call or a lookup', () async {
      final violations = await violationsOf(rule, '''
int parsed(String text) => int.tryParse(text)!;

int looked(Map<String, int> ages) => ages['ada']!;
''');

      expect(violations, [reportedAt(1, 46), reportedAt(3, 49)]);
    });

    test('each null assertion of a chain, in source order', () async {
      final violations = await violationsOf(rule, '''
class Node {
  Node? next;
}

Node third(Node? node) => node!.next!.next!;
''');

      expect(violations, [
        reportedAt(5, 31),
        reportedAt(5, 37),
        reportedAt(5, 43),
      ]);
    });

    test('a null assertion on the target of an assignment', () async {
      final violations = await violationsOf(rule, '''
class Node {
  Node? next;
}

void cut(Node? node) {
  node!.next = null;
}
''');

      expect(violations, [reportedAt(6, 7)]);
    });

    test('a null-assert pattern in a switch, an if-case and a '
        'declaration', () async {
      final violations = await violationsOf(rule, '''
int inSwitch(int? value) => switch (value) {
  final present! => present,
};

int inIfCase((int?, int) pair) {
  if (pair case (final left!, final right)) {
    return left + right;
  }
  return 0;
}

int inDeclaration((int?, int) pair) {
  final (left!, right) = pair;
  return left + right;
}
''');

      expect(violations, [
        reportedAt(2, 16),
        reportedAt(6, 28),
        reportedAt(13, 14),
      ]);
    });
  });

  group('avoid_non_null_assertion does not report', () {
    test('logical negation', () async {
      final violations = await violationsOf(rule, '''
bool not(bool flag) => !flag;

bool notEmpty(String text) => !text.isEmpty;
''');

      expect(violations, isEmpty);
    });

    test('the not-equal operator', () async {
      final violations = await violationsOf(rule, '''
bool differ(int? left, int? right) => left != right;

bool present(int? value) => value != null;
''');

      expect(violations, isEmpty);
    });

    test('the negated type test', () async {
      final violations = await violationsOf(rule, '''
bool notText(Object? value) => value is! String;
''');

      expect(violations, isEmpty);
    });

    test('null-aware operators and the null-check pattern', () async {
      final violations = await violationsOf(rule, '''
int? length(String? text) => text?.length;

int orZero(int? value) => value ?? 0;

int filled(int? value) {
  var current = value;
  current ??= 0;
  return current;
}

int checked(int? value) => switch (value) {
  final present? => present,
  _ => 0,
};
''');

      expect(violations, isEmpty);
    });

    test('an exclamation mark in a string or a comment', () async {
      final violations = await violationsOf(rule, r'''
// Careful! This comment is not code.

/// Greets loudly!
String greeting(String name) => 'Hello, $name!';
''');

      expect(violations, isEmpty);
    });
  });
}
