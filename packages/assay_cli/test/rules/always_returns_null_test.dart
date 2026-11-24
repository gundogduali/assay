import 'package:assay/assay.dart';
import 'package:test/test.dart';

import '../support/rule_harness.dart';
import '../support/text_places.dart';

void main() {
  const rule = AlwaysReturnsNull();

  /// Asserts that the rule reports [source] exactly at [places], each the
  /// first appearance of its text within the first appearance of its
  /// context, in source order.
  Future<void> expectReported(
    String source,
    List<(String, String)> places,
  ) async {
    expect(await violationsOf(rule, source), [
      for (final (text, inside) in places)
        isViolationOf(rule.name, rangeOfText(source, text, inside: inside)),
    ]);
  }

  group('always_returns_null declares', () {
    test('that it is an advisory Dart rule whose lowest preset is strict, '
        'without a fix and without rule parameters of its own', () {
      expect(rule.name, 'always_returns_null');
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

  group('always_returns_null reports', () {
    test('a function of a nullable type whose expression body is null, at '
        'its name, with the message and the how-to-fix text of the '
        'rule', () async {
      const source = '''
String? label(int count) => null;
''';
      final violations = await violationsOf(rule, source);

      expect(violations, [
        isViolationOf(rule.name, rangeOfText(source, 'label')),
      ]);
      expect(violations.single.message, rule.message);
      expect(violations.single.howToFix, rule.howToFix);
    });

    test('a body whose every return is null, an async function of a future '
        'that may be null, a getter and a static method, a member of a '
        'final class and of an enum, and a local function', () async {
      await expectReported(
        '''
int? find(List<int> items, int wanted) {
  if (items.isEmpty) return null;
  for (final item in items) {
    if (item == wanted) return (null);
  }
  return null;
}

Future<String?> load() async {
  return null;
}

final class Store {
  int? get cached => null;

  static Object? empty() => null;

  String? describe() {
    return null;
  }
}

enum Mode {
  plain;

  String? get symbol => null;
}

void run() {
  int? pick() => null;
  print(pick());
}
''',
        [
          ('find', 'int? find'),
          ('load', 'load()'),
          ('cached', 'get cached'),
          ('empty', 'empty()'),
          ('describe', 'describe()'),
          ('symbol', 'get symbol'),
          ('pick', 'pick()'),
        ],
      );
    });
  });

  group('always_returns_null does not report', () {
    test('a function that returns a value on one way, a type that is not '
        'nullable or not written, dynamic, Null, void, a type parameter and '
        'a function without a return', () async {
      await expectReported('''
int? find(List<int> items) {
  if (items.isEmpty) return null;
  return items.first;
}

dynamic loose() => null;

Null nothing() => null;

void done() {}

T? none<T>() => null;

int? fallsOff(bool ready) {
  if (ready) print(ready);
}

int? closures(List<int?> items) {
  items.add(() {
    return null;
  }());
  return items.first;
}
''', []);
    });

    test('an override, with or without the annotation, a member of a class '
        'that may be extended, of a final class that a class of its library '
        'extends, and of a mixin, a function given as a callback, and a '
        'placeholder', () async {
      await expectReported('''
abstract interface class Source {
  String? read();
}

final class Empty implements Source {
  String? read() => null;
}

class Base {
  String? hint() => null;
}

mixin Quiet {
  String? sound() => null;
}

String? noValidation(String? value) => null;

final check = noValidation;

String? later() {
  // TODO: read the cache.
  return null;
}

final class Directive {
  String? get uri => null;
}

final class ImportDirective extends Directive {
  @override
  String? get uri => 'dart:core';
}

final class Holder {
  void watch(void Function(String? Function()) listen) => listen(_nothing);

  String? _nothing() => null;
}
''', []);
    });
  });
}
