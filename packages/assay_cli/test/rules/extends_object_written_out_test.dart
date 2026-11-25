import 'package:assay/assay.dart';
import 'package:test/test.dart';

import '../support/rule_harness.dart';
import '../support/text_places.dart';

void main() {
  const rule = ExtendsObjectWrittenOut();

  /// Asserts that the rule reports [source] exactly at [texts], each the
  /// first appearance of its text.
  Future<void> expectReported(String source, List<String> texts) async {
    expect(await violationsOf(rule, source), [
      for (final text in texts)
        isViolationOf(rule.name, rangeOfText(source, text)),
    ]);
  }

  group('extends_object_written_out declares', () {
    test('that it is an advisory Dart rule whose lowest preset is '
        'recommended, with a fix and without rule parameters of its own', () {
      expect(rule.name, 'extends_object_written_out');
      expect(rule.tier, Tier.advisory);
      expect(rule.scope, RuleScope.dart);
      expect(rule.lowestPreset, Preset.recommended);
      expect(rule.fix.description, 'Delete the clause');
      expect(rule.parameterSchema.own, isEmpty);
    });

    test('a message and a how-to-fix text of one line each, and the address '
        'of its documentation page', () {
      expect(rule.message, isNot(contains('\n')));
      expect(rule.howToFix, isNot(contains('\n')));
      expect(rule.documentationAddress.pathSegments.last, rule.name);
    });
  });

  group('extends_object_written_out reports', () {
    test('a class that extends Object, at the clause, with the message and '
        'the how-to-fix text of the rule', () async {
      const source = 'class Plain extends Object {}\n';
      final violations = await violationsOf(rule, source);

      expect(violations, [
        isViolationOf(rule.name, rangeOfText(source, 'extends Object')),
      ]);
      expect(violations.single.message, rule.message);
      expect(violations.single.howToFix, rule.howToFix);
    });

    test('Object before a with and an implements clause, and a mixin on '
        'Object', () async {
      await expectReported(
        '''
mixin Loud on Object {}

abstract interface class Named {}

class Shouter extends Object with Loud implements Named {}
''',
        ['on Object', 'extends Object'],
      );
    });
  });

  group('extends_object_written_out is silent for', () {
    test('the bound Object? of a type parameter, and the bound Object, which '
        'excludes null', () async {
      await expectReported('''
class Box<T extends Object?> {}

class Strict<T extends Object> {}

T same<T extends Object?>(T value) => value;
''', []);
    });

    test('a class that extends another, a mixin on another, and a class '
        'Object of the code itself, while it reports the Object of dart:core '
        'under a prefix', () async {
      await expectReported(
        '''
import 'dart:core' as core;

class Base {}

class Child extends Base {}

mixin Kind on Base {}

class Object {}

class Mine extends Object {}

class Core extends core.Object {}
''',
        ['extends core.Object'],
      );
    });
  });

  group("the fix of extends_object_written_out in assay's engine", () {
    test('deletes the clause', () async {
      expect(
        await fixedSource(rule, '''
mixin Loud on Object {}

class Plain extends Object {}

class Shouter extends Object with Loud {}
'''),
        '''
mixin Loud {}

class Plain {}

class Shouter with Loud {}
''',
      );
    });

    test('is not offered where a comment stands in the clause', () async {
      const source = 'class Plain extends /* the root */ Object {}\n';
      expect(await violationsOf(rule, source), hasLength(1));
      expect(await fixedSource(rule, source), source);
    });
  });
}
