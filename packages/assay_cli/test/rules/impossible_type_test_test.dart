import 'package:assay/assay.dart';
import 'package:test/test.dart';

import '../support/rule_harness.dart';

void main() {
  const rule = ImpossibleTypeTest();

  /// A violation that covers [text], which starts at [line]:[column] and
  /// stays on that line.
  Matcher reportedAt(int line, int column, String text) => isViolationOf(
    'impossible_type_test',
    ViolationRange(
      startLine: line,
      startColumn: column,
      endLine: line,
      endColumn: column + text.length,
    ),
  );

  group('impossible_type_test declares', () {
    test('that it is a blocking Dart rule whose lowest preset is '
        'recommended, without a fix and without rule parameters of its '
        'own', () {
      expect(rule.name, 'impossible_type_test');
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

  group('impossible_type_test reports', () {
    test('an is of an int for a String, with the message and the how-to-fix '
        'text of the rule', () async {
      final violations = await violationsOf(rule, '''
bool check(int count) => count is String;
''');

      expect(violations, [reportedAt(1, 26, 'count is String')]);
      expect(violations.single.message, rule.message);
      expect(violations.single.howToFix, rule.howToFix);
    });

    test('is!, as, whereType and cast, between closed types and between a '
        'closed type and a class of its own', () async {
      final violations = await violationsOf(rule, '''
enum Color { red, green }

class Holder {}

void run(String name, Color color, Holder holder, Iterable<String> codes) {
  print(name is! bool);
  print(name as Color);
  print(color is Holder);
  print(holder is int);
  print(codes.whereType<int>());
  print(codes.cast<Color>());
}
''');

      expect(violations, [
        reportedAt(6, 9, 'name is! bool'),
        reportedAt(7, 9, 'name as Color'),
        reportedAt(8, 9, 'color is Holder'),
        reportedAt(9, 9, 'holder is int'),
        reportedAt(10, 15, 'whereType'),
        reportedAt(11, 15, 'cast'),
      ]);
    });

    test('a nullable value cast to a type that is not nullable, which throws '
        'for null as well', () async {
      final violations = await violationsOf(rule, '''
int run(String? text) => text as int;
''');

      expect(violations, [reportedAt(1, 26, 'text as int')]);
    });
  });

  group('impossible_type_test does not report', () {
    test('an int and a double, which on the web are the same numbers, nor a '
        'number and num', () async {
      final violations = await violationsOf(rule, '''
void run(int count, double ratio, num value) {
  print(count is double);
  print(ratio is int);
  print(ratio as int);
  print(value is int);
  print(count is num);
}
''');

      expect(violations, isEmpty);
    });

    test('two classes that a third class can implement both of, a supertype '
        'of a closed type, and a type the value can have', () async {
      final violations = await violationsOf(rule, '''
abstract class Holder {}

abstract class Named {}

enum Color { red }

void run(Holder holder, Object value, Comparable<num> order, String name) {
  print(holder is Named);
  print(value is int);
  print(order is int);
  print(name is Pattern);
  print(Color.red is Enum);
}
''');

      expect(violations, isEmpty);
    });

    test('a type variable, an extension type, FutureOr, dynamic, a function '
        'type, a record and Null, and a generic enum beside a type that is '
        'not closed', () async {
      final violations = await violationsOf(rule, '''
import 'dart:async';

extension type Meters(int value) {}

enum Box<T> { empty }

abstract class Holder {}

void run<T>(
  T value,
  Meters meters,
  FutureOr<int> later,
  dynamic anything,
  void Function() callback,
  (int, int) pair,
  Box<int> box,
  String name,
) {
  print(value is String);
  print(meters is String);
  print(later is String);
  print(anything is String);
  print(callback is String);
  print(pair is String);
  print(box is Holder);
  print(null is String);
  print(name is T);
  print(name is Meters);
}
''');

      expect(violations, isEmpty);
    });

    test('a test where both sides can be null, which null passes', () async {
      final violations = await violationsOf(rule, '''
void run(String? text, Iterable<String?> codes) {
  print(text is int?);
  print(text as int?);
  print(codes.whereType<int?>());
}
''');

      expect(violations, isEmpty);
    });

    test("a pattern that never matches, which is the analyzer's, and a "
        "whereType of a class of its own that is not the SDK's", () async {
      final violations = await violationsOf(rule, '''
class Bag {
  Iterable<T> whereType<T>() => const [];
}

void run(Bag bag, int count) {
  if (count case String _) print(count);
  print(bag.whereType<int>());
}
''');

      expect(violations, isEmpty);
    });
  });

  group("impossible_type_test, in assay's engine,", () {
    test('is silenced by a suppression that names it by its name alone, '
        'with its justification', () async {
      final violations = await violationsOf(rule, '''
void run(int count) {
  // The check stays until the old String counts are gone.
  // ignore: impossible_type_test
  print(count is String);
  print(count is String);
}
''');

      expect(violations, [reportedAt(5, 9, 'count is String')]);
    });
  });
}
