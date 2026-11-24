import 'package:assay/assay.dart';
import 'package:test/test.dart';

import '../support/rule_harness.dart';

void main() {
  const rule = NullIntoNonNullableFuture();

  /// A violation that covers [text], which starts at [line]:[column] and
  /// stays on that line.
  Matcher reportedAt(int line, int column, String text) => isViolationOf(
    'null_into_non_nullable_future',
    ViolationRange(
      startLine: line,
      startColumn: column,
      endLine: line,
      endColumn: column + text.length,
    ),
  );

  group('null_into_non_nullable_future declares', () {
    test('that it is an advisory Dart rule whose lowest preset is '
        'recommended, without a fix and without rule parameters of its '
        'own', () {
      expect(rule.name, 'null_into_non_nullable_future');
      expect(rule.tier, Tier.advisory);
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

  group('null_into_non_nullable_future reports', () {
    test('a nullable value given to Future<int>.value, with the message and '
        'the how-to-fix text of the rule', () async {
      final violations = await violationsOf(rule, '''
Future<int> cached(int? last) => Future<int>.value(last);
''');

      expect(violations, [reportedAt(1, 52, 'last')]);
      expect(violations.single.message, rule.message);
      expect(violations.single.howToFix, rule.howToFix);
    });

    test(
      'a nullable value given to Future.value whose type is inferred, '
      'and to complete of a Completer<String>, also a nullable future',
      () async {
        final violations = await violationsOf(rule, '''
import 'dart:async';

int? find() => null;

Future<int> first() => Future.value(find());

void finish(Completer<String> done, Future<String>? pending) {
  done.complete(pending);
}
''');

        expect(violations, [
          reportedAt(5, 37, 'find()'),
          reportedAt(8, 17, 'pending'),
        ]);
      },
    );
  });

  group('null_into_non_nullable_future does not report', () {
    test('a value that is not nullable, a future whose type is nullable, '
        'void or a type parameter, and a value of dynamic', () async {
      final violations = await violationsOf(rule, '''
import 'dart:async';

void run<T>(int count, int? maybe, T value, dynamic raw) {
  Future<int>.value(count);
  Future<int?>.value(maybe);
  Future<void>.value(maybe);
  Future<T>.value(value);
  Future<int>.value(raw as int);
  Completer<int?>().complete(maybe);
  Completer<T>().complete(value);
}
''');

      expect(violations, isEmpty);
    });

    test("a missing value and a literal null, which are the analyzer's own "
        'warning', () async {
      final violations = await violationsOf(rule, '''
import 'dart:async';

void run(Completer<int> done) {
  // The analyzer warns of these two already.
  // ignore: null_argument_to_non_null_type
  Future<int>.value();
  // ignore: null_argument_to_non_null_type
  done.complete(null);
}
''');

      expect(violations, isEmpty);
    });

    test('a field that a null test before it guards, which the test does '
        'not promote', () async {
      final violations = await violationsOf(rule, '''
class Cache {
  int? last;

  Future<int> read() => last != null ? Future<int>.value(last) : load();

  Future<int> load() async => 0;
}
''');

      expect(violations, isEmpty);
    });

    test('a method named complete or value of another class', () async {
      final violations = await violationsOf(rule, '''
class Task {
  Task.value(int? seed);

  void complete(int? result) {}
}

void run(int? maybe) {
  Task.value(maybe).complete(maybe);
}
''');

      expect(violations, isEmpty);
    });
  });

  group("null_into_non_nullable_future, in assay's engine,", () {
    test('is silenced by a suppression that names it by its name alone, '
        'with its justification', () async {
      final violations = await violationsOf(rule, '''
void run(int? first, int? second) {
  // The caller checks both for null before.
  // ignore: null_into_non_nullable_future
  Future<int>.value(first);
  Future<int>.value(second);
}
''');

      expect(violations, [reportedAt(5, 21, 'second')]);
    });
  });
}
