import 'package:assay/assay.dart';
import 'package:test/test.dart';

import '../support/rule_harness.dart';

void main() {
  const rule = NestedFuture();

  /// A violation that covers [text], which starts at [line]:[column] and
  /// stays on that line.
  Matcher reportedAt(int line, int column, String text) => isViolationOf(
    'nested_future',
    ViolationRange(
      startLine: line,
      startColumn: column,
      endLine: line,
      endColumn: column + text.length,
    ),
  );

  group('nested_future declares', () {
    test('that it is an advisory Dart rule whose lowest preset is strict, '
        'without a fix and without rule parameters of its own', () {
      expect(rule.name, 'nested_future');
      expect(rule.tier, Tier.advisory);
      expect(rule.scope, RuleScope.dart);
      expect(rule.lowestPreset, Preset.strict);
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

  group('nested_future reports', () {
    test('a written future of a future, with the message and the how-to-fix '
        'text of the rule', () async {
      final violations = await violationsOf(rule, '''
Future<Future<int>> load() async => Future<int>.value(1);
''');

      expect(violations, [reportedAt(1, 1, 'Future<Future<int>>')]);
      expect(violations.single.message, rule.message);
      expect(violations.single.howToFix, rule.howToFix);
    });

    test(
      'a FutureOr of a future, a nullable inner future, one in a type '
      'argument, a parameter and a variable, and a deeper one once',
      () async {
        final violations = await violationsOf(rule, r'''
import 'dart:async';

void run(
  FutureOr<Future<int>> either,
  List<Future<Future<int>?>> pending,
) {
  Future<Future<Future<int>>>? deep;
  print('$either $pending $deep');
}
''');

        expect(violations, [
          reportedAt(4, 3, 'FutureOr<Future<int>>'),
          reportedAt(5, 8, 'Future<Future<int>?>'),
          reportedAt(7, 3, 'Future<Future<Future<int>>>?'),
        ]);
      },
    );
  });

  group('nested_future does not report', () {
    test('a future of another type, a stream of futures, a future of a '
        'FutureOr, and an inferred future of a future', () async {
      final violations = await violationsOf(rule, r'''
import 'dart:async';

Future<int> load() async => 1;

void run(
  Future<List<Future<int>>> lists,
  Stream<Future<int>> stream,
  Future<FutureOr<int>> either,
) {
  final inferred = Future.value(load());
  print('$lists $stream $either $inferred');
}
''');

      expect(violations, isEmpty);
    });
  });

  group("nested_future, in assay's engine,", () {
    test('is silenced by a suppression that names it by its name alone, '
        'with its justification', () async {
      final violations = await violationsOf(rule, '''
// The scheduler gives the job, which starts when it is awaited.
// ignore: nested_future
Future<Future<int>>? first;
Future<Future<int>>? second;
''');

      expect(violations, [reportedAt(4, 1, 'Future<Future<int>>?')]);
    });
  });
}
