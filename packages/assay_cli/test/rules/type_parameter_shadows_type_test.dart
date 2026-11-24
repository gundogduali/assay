import 'package:assay/assay.dart';
import 'package:test/test.dart';

import '../support/rule_harness.dart';

void main() {
  const rule = TypeParameterShadowsType();

  /// A violation that covers [text], which starts at [line]:[column] and
  /// stays on that line.
  Matcher reportedAt(int line, int column, String text) => isViolationOf(
    'type_parameter_shadows_type',
    ViolationRange(
      startLine: line,
      startColumn: column,
      endLine: line,
      endColumn: column + text.length,
    ),
  );

  group('type_parameter_shadows_type declares', () {
    test('that it is an advisory Dart rule whose lowest preset is strict, '
        'without a fix and without rule parameters of its own', () {
      expect(rule.name, 'type_parameter_shadows_type');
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

  group('type_parameter_shadows_type reports', () {
    test('a type parameter named like a class of the file, with the message '
        'and the how-to-fix text of the rule', () async {
      final violations = await violationsOf(rule, '''
class Entry {}

class Cache<Entry> {}
''');

      expect(violations, [reportedAt(3, 13, 'Entry')]);
      expect(violations.single.message, rule.message);
      expect(violations.single.howToFix, rule.howToFix);
    });

    test('a type parameter of a method, a function, a mixin and a typedef '
        'named like a type that the file names elsewhere, of the SDK or its '
        'own', () async {
      final violations = await violationsOf(rule, r'''
enum Status { open }

typedef Handler = void Function();

mixin Keeper<Status> {}

class Store {
  void put<String>(Object value) {}
}

Handler? make<Handler>() => null;

typedef Maker<Duration> = Duration Function();

String describe(Duration time) => '$time';
''');

      expect(violations, [
        reportedAt(5, 14, 'Status'),
        reportedAt(8, 12, 'String'),
        reportedAt(11, 15, 'Handler'),
        reportedAt(13, 15, 'Duration'),
      ]);
    });
  });

  group('type_parameter_shadows_type does not report', () {
    test('a name that the file never names as a type, a name it names only '
        'with an import prefix, and a type parameter that hides another '
        "type parameter, which is the SDK lint's", () async {
      final violations = await violationsOf(rule, '''
import 'dart:core' as core;

class Box<Duration> {
  void each<T>(core.List<T> items) {}
}

class Pair<T> {
  void swap<T>() {}
}

core.Uri? address;
class Holder<Uri> {}
''');

      expect(violations, isEmpty);
    });
  });

  group("type_parameter_shadows_type, in assay's engine,", () {
    test('is silenced by a suppression that names it by its name alone, '
        'with its justification', () async {
      final violations = await violationsOf(rule, '''
class Entry {}

// The parameter is the entry of the cache by the convention of its callers.
// ignore: type_parameter_shadows_type
class Cache<Entry> {}

class Store<Entry> {}
''');

      expect(violations, [reportedAt(7, 13, 'Entry')]);
    });
  });
}
