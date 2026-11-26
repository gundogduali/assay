import 'package:assay/assay.dart';
import 'package:test/test.dart';

import '../support/rule_harness.dart';

void main() {
  const rule = TearOffInString();

  /// A violation that covers [text], which starts at [line]:[column] and
  /// stays on that line.
  Matcher reportedAt(int line, int column, String text) => isViolationOf(
    'tear_off_in_string',
    ViolationRange(
      startLine: line,
      startColumn: column,
      endLine: line,
      endColumn: column + text.length,
    ),
  );

  group('tear_off_in_string declares', () {
    test('that it is an advisory Dart rule whose lowest preset is '
        'recommended, with a fix and the rule parameter logging_calls, '
        'which names no call by default', () {
      expect(rule.name, 'tear_off_in_string');
      expect(rule.tier, Tier.advisory);
      expect(rule.scope, RuleScope.dart);
      expect(rule.lowestPreset, Preset.recommended);
      expect(rule.fix.description, 'Call the method or the function');
      expect(rule.parameterSchema.own, [TearOffInString.loggingCalls]);
      expect(TearOffInString.loggingCalls.name, 'logging_calls');
      expect(TearOffInString.loggingCalls.defaultValue, isEmpty);
    });

    test('a message and a how-to-fix text of one line each, and the address '
        'of its documentation page', () {
      expect(rule.message, isNot(contains('\n')));
      expect(rule.howToFix, isNot(contains('\n')));
      expect(rule.documentationAddress.pathSegments.last, rule.name);
    });
  });

  group('tear_off_in_string reports', () {
    test('an interpolated method, with the message and the how-to-fix text '
        'of the rule', () async {
      final violations = await violationsOf(rule, r'''
class Cart {
  int total() => 0;

  String get label => 'Total: $total';
}
''');

      expect(violations, [reportedAt(4, 32, 'total')]);
      expect(violations.single.message, rule.message);
      expect(violations.single.howToFix, rule.howToFix);
    });

    test('a function, a local function, a static method and a method of '
        'another object, interpolated, given to print and to log of '
        'dart:developer, also by name, and to a method of a logger', () async {
      final violations = await violationsOf(rule, r'''
import 'dart:developer';

class Cart {
  static int count() => 0;

  int total() => 0;
}

class AppLogger {
  void info(Object message) {}
}

int version() => 1;

void run(Cart cart, AppLogger logger) {
  String name() => 'cart';
  print('$version ${name} ${Cart.count} ${cart.total}');
  print(cart.total);
  log('total', error: cart.total);
  logger.info(version);
}
''');

      expect(violations, [
        reportedAt(17, 11, 'version'),
        reportedAt(17, 21, 'name'),
        reportedAt(17, 29, 'Cart.count'),
        reportedAt(17, 43, 'cart.total'),
        reportedAt(18, 9, 'cart.total'),
        reportedAt(19, 23, 'cart.total'),
        reportedAt(20, 15, 'version'),
      ]);
    });

    test('a tear-off given to a call that the rule parameter logging_calls '
        'names', () async {
      final violations = await violationsOf(
        rule,
        '''
void report(Object message) {}

int version() => 1;

void run() => report(version);
''',
        parameters: {
          'logging_calls': ['report'],
        },
      );

      expect(violations, [reportedAt(5, 22, 'version')]);
    });

    test('a tear-off given to a debugPrint that a variable holds, as Flutter '
        'declares it, and to a logger that a field holds', () async {
      final violations = await violationsOf(rule, '''
void Function(Object? message) debugPrint = print;

class Screen {
  final void Function(Object) log = print;
}

int version() => 1;

void run(Screen screen) {
  debugPrint(version);
  screen.log(version);
}
''');

      expect(violations, [
        reportedAt(10, 14, 'version'),
        reportedAt(11, 14, 'version'),
      ]);
    });
  });

  group('tear_off_in_string does not report', () {
    test('a call, a getter, and a variable or a field that holds a '
        'function', () async {
      final violations = await violationsOf(rule, r'''
class Cart {
  Cart(this.onPaid);

  final void Function() onPaid;

  int get size => 0;

  int total() => 0;
}

void run(Cart cart, String Function() describe) {
  print('${cart.total()} ${cart.size} ${cart.onPaid} $describe');
  print(describe);
}
''');

      expect(violations, isEmpty);
    });

    test(
      'a tear-off given on purpose: to identical, to a map, to a call '
      'inside the argument of print, and to a call that logs nothing',
      () async {
        final violations = await violationsOf(rule, '''
int version() => 1;

void keep(Object value) {}

void run(List<int> items) {
  print(identical(version, version));
  print(items.map((item) => item).where(items.contains));
  keep(version);
  final named = <String, Object>{'version': version};
  print(named.length);
}
''');

        expect(violations, isEmpty);
      },
    );
  });

  group("tear_off_in_string, in assay's engine,", () {
    test('is silenced by a suppression that names it by its name alone, '
        'with its justification', () async {
      final violations = await violationsOf(rule, '''
int version() => 1;

void run() {
  // The log shows which function it is.
  // ignore: tear_off_in_string
  print(version);
  print(version);
}
''');

      expect(violations, [reportedAt(7, 9, 'version')]);
    });
  });

  group("the fix of tear_off_in_string in assay's engine", () {
    test('calls the method or the function, in braces where the '
        'interpolation has none', () async {
      expect(
        await fixedSource(rule, r'''
class Cart {
  int total([int discount = 0]) => 0;
}

int version({int major = 1}) => major;

void run(Cart cart) {
  print('$version ${cart.total}');
  print(version);
}
'''),
        r'''
class Cart {
  int total([int discount = 0]) => 0;
}

int version({int major = 1}) => major;

void run(Cart cart) {
  print('${version()} ${cart.total()}');
  print(version());
}
''',
      );
    });

    test('is not offered where the method or the function takes a required '
        'argument', () async {
      const source = r'''
int twice(int value) => value * 2;

int scaled({required int by}) => by;

void run() => print('$twice $scaled');
''';

      expect(await fixedSource(rule, source), source);
    });
  });
}
