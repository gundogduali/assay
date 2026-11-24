import 'package:assay/assay.dart';
import 'package:test/test.dart';

import '../support/rule_harness.dart';

void main() {
  const rule = UnusedTypeParameter();

  /// A violation that covers [text], which starts at [line]:[column] and
  /// stays on that line.
  Matcher reportedAt(int line, int column, String text) => isViolationOf(
    'unused_type_parameter',
    ViolationRange(
      startLine: line,
      startColumn: column,
      endLine: line,
      endColumn: column + text.length,
    ),
  );

  group('unused_type_parameter declares', () {
    test('that it is an advisory Dart rule whose lowest preset is strict, '
        'without a fix and without rule parameters of its own', () {
      expect(rule.name, 'unused_type_parameter');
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

  group('unused_type_parameter reports', () {
    test('a type parameter of a top-level function that nothing uses, with '
        'the message and the how-to-fix text of the rule', () async {
      final violations = await violationsOf(rule, '''
void log<T>(Object message) => print(message);
''');

      expect(violations, [reportedAt(1, 10, 'T')]);
      expect(violations.single.message, rule.message);
      expect(violations.single.howToFix, rule.howToFix);
    });

    test('a type parameter of a method, of a static method, of a local '
        'function and of a method of an extension, and the one of two that '
        'is not used', () async {
      final violations = await violationsOf(rule, '''
class Store {
  void put<T>(String key, Object value) => print(key);

  static void clear<T>() => print('clear');

  K first<K, V>(List<K> keys) => keys.first;
}

extension Words on String {
  int count<T>() => length;
}

void run() {
  void inner<T>() => print('inner');
  inner<int>();
}
''');

      expect(violations, [
        reportedAt(2, 12, 'T'),
        reportedAt(4, 21, 'T'),
        reportedAt(6, 14, 'V'),
        reportedAt(10, 13, 'T'),
        reportedAt(14, 14, 'T'),
      ]);
    });

    test('a type parameter whose name only a class of the same name outside '
        'its function has, which is not it', () async {
      final violations = await violationsOf(rule, '''
class Item {}

void log<Item>(Object message) => print(message);

Item? last;
''');

      expect(violations, [reportedAt(3, 10, 'Item')]);
    });
  });

  group('unused_type_parameter does not report', () {
    test('a type parameter used in the return type, in a parameter, in a '
        'bound, as a type argument, in a type test and as a type '
        'literal', () async {
      final violations = await violationsOf(rule, r'''
T? read<T>() => null;

void write<T>(T value) => print(value);

void sort<E extends Comparable<B>, B>(List<E> items) => items.sort();

List<T> empty<T>() => <T>[];

bool isOf<T>(Object value) => value is T;

String nameOf<T>() => '$T';
''');

      expect(violations, isEmpty);
    });

    test('an override, with or without the annotation, an abstract and an '
        'external method, and a type parameter of underscores', () async {
      final violations = await violationsOf(rule, '''
abstract class Handler {
  void handle<T>(Object event);
}

class Printer implements Handler {
  @override
  void handle<T>(Object event) => print(event);
}

class Quiet extends Handler {
  void handle<T>(Object event) {}
}

class Native {
  external void call<T>();
}

void skip<_>() => print('skip');
''');

      expect(violations, isEmpty);
    });
  });

  group("unused_type_parameter, in assay's engine,", () {
    test('is silenced by a suppression that names it by its name alone, '
        'with its justification', () async {
      final violations = await violationsOf(rule, '''
// Callers name the type for the reader; the log does not need it.
// ignore: unused_type_parameter
void log<T>(Object message) => print(message);

void again<T>(Object message) => print(message);
''');

      expect(violations, [reportedAt(5, 12, 'T')]);
    });
  });
}
