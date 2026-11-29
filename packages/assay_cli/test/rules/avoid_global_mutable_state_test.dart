import 'package:assay/assay.dart';
import 'package:test/test.dart';

import '../support/rule_harness.dart';

void main() {
  const rule = AvoidGlobalMutableState();

  /// A violation that covers [name], the name of a variable, which starts at
  /// [line]:[column].
  Matcher reportedAt(int line, int column, String name) => isViolationOf(
    'avoid_global_mutable_state',
    ViolationRange(
      startLine: line,
      startColumn: column,
      endLine: line,
      endColumn: column + name.length,
    ),
  );

  group('avoid_global_mutable_state declares', () {
    test('that it is an advisory Dart rule', () {
      expect(rule.name, 'avoid_global_mutable_state');
      expect(rule.tier, Tier.advisory);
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

    test('the address of its documentation page', () {
      expect(
        rule.documentationAddress.pathSegments.last,
        'avoid_global_mutable_state',
      );
    });
  });

  group('avoid_global_mutable_state reports', () {
    test('a top-level variable that is neither final nor const, at its '
        'name, with the message and the how-to-fix text of the rule', () async {
      final violations = await violationsOf(rule, '''
int counter = 0;
''');

      expect(violations, [reportedAt(1, 5, 'counter')]);
      expect(violations.single.message, rule.message);
      expect(violations.single.howToFix, rule.howToFix);
    });

    test('a top-level variable declared with var, with a type, with late '
        'or with no initializer', () async {
      final violations = await violationsOf(rule, '''
var total = 0;

String? lastError;

late int limit;

List<String> names = [];
''');

      expect(violations, [
        reportedAt(1, 5, 'total'),
        reportedAt(3, 9, 'lastError'),
        reportedAt(5, 10, 'limit'),
        reportedAt(7, 14, 'names'),
      ]);
    });

    test('a static field of a class, a mixin, an enum, an extension and an '
        'extension type', () async {
      final violations = await violationsOf(rule, '''
class Registry {
  static int count = 0;
}

mixin Counting {
  static int calls = 0;
}

enum Mode {
  light,
  dark;

  static Mode current = light;
}

extension Parsing on String {
  static int parsed = 0;
}

extension type Id(int value) {
  static int next = 0;
}
''');

      expect(violations, [
        reportedAt(2, 14, 'count'),
        reportedAt(6, 14, 'calls'),
        reportedAt(13, 15, 'current'),
        reportedAt(17, 14, 'parsed'),
        reportedAt(21, 14, 'next'),
      ]);
    });

    test('each variable of one declaration', () async {
      final violations = await violationsOf(rule, '''
int first = 1, second = 2;
''');

      expect(violations, [
        reportedAt(1, 5, 'first'),
        reportedAt(1, 16, 'second'),
      ]);
    });

    test('a static late variable', () async {
      final violations = await violationsOf(rule, '''
class Registry {
  static late Registry instance;
}
''');

      expect(violations, [reportedAt(2, 24, 'instance')]);
    });

    test('an external variable that is neither final nor const', () async {
      final violations = await violationsOf(rule, '''
external int nativeCounter;
''');

      expect(violations, [reportedAt(1, 14, 'nativeCounter')]);
    });
  });

  group('avoid_global_mutable_state does not report', () {
    test('a top-level variable or a static field that is final or '
        'const', () async {
      final violations = await violationsOf(rule, '''
const limit = 10;

final names = <String>[];

late final int total;

class Registry {
  static const size = 1;

  static final Registry instance = Registry();

  static late final int seed;
}
''');

      expect(violations, isEmpty);
    });

    test('a private top-level variable or static field, and a static field '
        'of a private class, mixin, enum, extension or extension type, or of '
        'an unnamed extension', () async {
      final violations = await violationsOf(rule, '''
int _counter = 0;

abstract final class AppErrorBinding {
  static bool _installed = false;

  static late AppErrorBinding _instance;

  static void install() {
    if (_installed) return;
    _installed = true;
    _counter++;
  }

  static AppErrorBinding get instance => _instance;
}

class _Cache {
  static int hits = 0;
}

mixin _Counting {
  static int calls = 0;
}

enum _Mode {
  light,
  dark;

  static _Mode current = light;
}

extension _Parsing on String {
  static int parsed = 0;
}

extension on int {
  static int seen = 0;
}

extension type _Id(int value) {
  static int next = 0;
}
''');

      expect(violations, isEmpty);
    });

    test('an instance field and a local variable', () async {
      final violations = await violationsOf(rule, '''
class Counter {
  int count = 0;

  late int step;
}

int twice(int value) {
  var result = value;
  result *= 2;
  return result;
}
''');

      expect(violations, isEmpty);
    });

    test('a getter, a setter, a function or a static method', () async {
      final violations = await violationsOf(rule, '''
int get now => 0;

set now(int value) {
  print(value);
}

int twice(int value) => value * 2;

class Clock {
  static int get offset => 0;

  static set offset(int value) {
    print(value);
  }

  static int read() => 0;
}
''');

      expect(violations, isEmpty);
    });
  });
}
