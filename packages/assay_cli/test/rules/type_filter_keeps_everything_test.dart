import 'package:assay/assay.dart';
import 'package:test/test.dart';

import '../support/rule_harness.dart';
import '../support/text_places.dart';

void main() {
  const rule = TypeFilterKeepsEverything();

  /// Asserts that the rule reports [source] exactly at [places], each a
  /// text with the text around it that tells it apart.
  Future<void> expectReported(
    String source,
    List<(String, String)> places,
  ) async {
    expect(await violationsOf(rule, source), [
      for (final (text, inside) in places)
        isViolationOf(rule.name, rangeOfText(source, text, inside: inside)),
    ]);
  }

  group('type_filter_keeps_everything declares', () {
    test('that it is an advisory Dart rule whose lowest preset is '
        'recommended, without a fix and without rule parameters of its '
        'own', () {
      expect(rule.name, 'type_filter_keeps_everything');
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

  group('type_filter_keeps_everything reports', () {
    test('whereType of the type of the elements, at its name, with the '
        'message and the how-to-fix text of the rule', () async {
      const source = '''
Iterable<String> texts(List<String> names) => names.whereType<String>();
''';
      final violations = await violationsOf(rule, source);

      expect(violations, [
        isViolationOf(rule.name, rangeOfText(source, 'whereType')),
      ]);
      expect(violations.single.message, rule.message);
      expect(violations.single.howToFix, rule.howToFix);
    });

    test('whereType of a wider type, of a type inferred from the context, '
        'and nonNulls of elements that cannot be null', () async {
      await expectReported(
        '''
Iterable<num> numbers(Set<int> counts) => counts.whereType<num>();
Iterable<int> inferred(List<int> counts) => counts.whereType();
Iterable<int> present(List<int> counts) => counts.nonNulls;
Iterable<int> chained(List<int> counts) => counts.map((c) => c).nonNulls;
''',
        [
          ('whereType', 'counts.whereType<num>'),
          ('whereType', 'counts.whereType()'),
          ('nonNulls', 'counts.nonNulls'),
          ('nonNulls', '.map((c) => c).nonNulls'),
        ],
      );
    });
  });

  group('type_filter_keeps_everything is silent for', () {
    test('whereType of a narrower type, and nonNulls of elements that may be '
        'null', () async {
      await expectReported('''
Iterable<int> counts(List<num> values) => values.whereType<int>();
Iterable<String> present(List<String?> names) => names.nonNulls;
Iterable<Object> objects(List<dynamic> values) => values.whereType<Object>();
Iterable<T> some<T>(List<T> values) => values.nonNulls.cast<T>();
''', []);
    });

    test('a member of the same name of a class of the code itself', () async {
      await expectReported('''
class Bag {
  Iterable<T> whereType<T>() => const [];
  List<int> get nonNulls => const [];
}

Iterable<int> pick(Bag bag) => bag.whereType<int>();
List<int> all(Bag bag) => bag.nonNulls;
''', []);
    });
  });
}
