import 'package:assay/assay.dart';
import 'package:test/test.dart';

import '../support/rule_harness.dart';

void main() {
  const rule = AvoidLate();

  /// A violation that covers [name], the name of a variable, which starts at
  /// [line]:[column].
  Matcher reportedAt(int line, int column, String name) => isViolationOf(
    'avoid_late',
    ViolationRange(
      startLine: line,
      startColumn: column,
      endLine: line,
      endColumn: column + name.length,
    ),
  );

  group('avoid_late declares', () {
    test('that it is an advisory Dart rule', () {
      expect(rule.name, 'avoid_late');
      expect(rule.tier, Tier.advisory);
      expect(rule.scope, RuleScope.dart);
    });

    test('the rule parameter allow_final, false by default', () {
      expect(
        rule.parameterSchema.parameters.map((parameter) => parameter.name),
        ['enabled', 'exclude', 'allow_final'],
      );

      final allowFinal = rule.parameterSchema.find('allow_final');
      expect(allowFinal, isA<BoolRuleParameter>());
      expect(allowFinal?.defaultValue, isFalse);
    });

    test('a message and a how-to-fix text of one line each', () {
      expect(rule.message, isNotEmpty);
      expect(rule.message, isNot(contains('\n')));
      expect(rule.howToFix, isNotEmpty);
      expect(rule.howToFix, isNot(contains('\n')));
    });

    test('the address of its documentation page', () {
      expect(rule.documentationAddress.pathSegments.last, 'avoid_late');
    });
  });

  group('avoid_late reports', () {
    test('a late field with no initializer, at its name, with the message '
        'and the how-to-fix text of the rule', () async {
      final violations = await violationsOf(rule, '''
class Session {
  late String token;
}
''');

      expect(violations, [reportedAt(2, 15, 'token')]);
      expect(violations.single.message, rule.message);
      expect(violations.single.howToFix, rule.howToFix);
    });

    test('a late top-level variable, a late static field and a late local '
        'variable', () async {
      final violations = await violationsOf(rule, '''
late int counter;

class Registry {
  static late Registry instance;
}

int twice(int value) {
  late int result;
  result = value * 2;
  return result;
}
''');

      expect(violations, [
        reportedAt(1, 10, 'counter'),
        reportedAt(4, 24, 'instance'),
        reportedAt(8, 12, 'result'),
      ]);
    });

    test('a late final variable with no initializer', () async {
      final violations = await violationsOf(rule, '''
late final int limit;

class Page {
  late final String title;
}
''');

      expect(violations, [
        reportedAt(1, 16, 'limit'),
        reportedAt(4, 21, 'title'),
      ]);
    });

    test('each variable of one declaration that has no initializer', () async {
      final violations = await violationsOf(rule, '''
late int first, second = 2, third;
''');

      expect(violations, [
        reportedAt(1, 10, 'first'),
        reportedAt(1, 29, 'third'),
      ]);
    });

    test('a late variable that is declared with var or with no type', () async {
      final violations = await violationsOf(rule, '''
late var pending;

class Cache {
  late final entries;
}
''');

      expect(violations, [
        reportedAt(1, 10, 'pending'),
        reportedAt(4, 14, 'entries'),
      ]);
    });

    test('a late final variable when allow_final is false', () async {
      final violations = await violationsOf(
        rule,
        '''
late final int limit;

class Page {
  late final String title;
}
''',
        parameters: {'allow_final': false},
      );

      expect(violations, [
        reportedAt(1, 16, 'limit'),
        reportedAt(4, 21, 'title'),
      ]);
    });

    test(
      'a late variable that is not final when allow_final is true',
      () async {
        final violations = await violationsOf(
          rule,
          '''
late int counter;

late final int limit;
''',
          parameters: {'allow_final': true},
        );

        expect(violations, [reportedAt(1, 10, 'counter')]);
      },
    );
  });

  group('avoid_late does not report', () {
    test('a late variable with an initializer', () async {
      final violations = await violationsOf(rule, '''
late final int limit = compute();

late int counter = 0;

class Page {
  late final String title = 'Home';

  static late final Page home = Page();
}

int compute() {
  late final value = 21 * 2;
  return value;
}
''');

      expect(violations, isEmpty);
    });

    test('a variable with no initializer that is not late', () async {
      final violations = await violationsOf(rule, '''
int? counter;

class Page {
  Page(this.title);

  final String title;

  String? subtitle;

  static Page? home;
}

int twice(int value) {
  int result;
  result = value * 2;
  return result;
}
''');

      expect(violations, isEmpty);
    });

    test('a late final variable with no initializer when allow_final is '
        'true', () async {
      final violations = await violationsOf(
        rule,
        '''
late final int limit;

class Page {
  late final String title;

  static late final Page home;
}

int compute() {
  late final int value;
  value = 42;
  return value;
}
''',
        parameters: {'allow_final': true},
      );

      expect(violations, isEmpty);
    });

    test('the word in a name, a string or a comment', () async {
      final violations = await violationsOf(rule, '''
// A late variable is checked at run time.

/// Whether the delivery is late.
const lateLabel = 'late';

bool isLate(String late) => late == lateLabel;
''');

      expect(violations, isEmpty);
    });
  });
}
