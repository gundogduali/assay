import 'package:assay/assay.dart';
import 'package:test/test.dart';

import '../support/rule_harness.dart';
import '../support/text_places.dart';

void main() {
  const rule = OneElementCollectionReadBack();

  /// Asserts that the rule reports [source] exactly at [texts], each the
  /// first appearance of its text.
  Future<void> expectReported(String source, List<String> texts) async {
    expect(await violationsOf(rule, source), [
      for (final text in texts)
        isViolationOf(rule.name, rangeOfText(source, text)),
    ]);
  }

  group('one_element_collection_read_back declares', () {
    test('that it is an advisory Dart rule whose lowest preset is '
        'recommended, with a fix and without rule parameters of its own', () {
      expect(rule.name, 'one_element_collection_read_back');
      expect(rule.tier, Tier.advisory);
      expect(rule.scope, RuleScope.dart);
      expect(rule.lowestPreset, Preset.recommended);
      expect(rule.fix.description, 'Write the element itself');
      expect(rule.parameterSchema.own, isEmpty);
    });

    test('a message and a how-to-fix text of one line each, and the address '
        'of its documentation page', () {
      expect(rule.message, isNot(contains('\n')));
      expect(rule.howToFix, isNot(contains('\n')));
      expect(rule.documentationAddress.pathSegments.last, rule.name);
    });
  });

  group('one_element_collection_read_back reports', () {
    test('first of a list of one element, at the reading, with the message '
        'and the how-to-fix text of the rule', () async {
      const source = 'int first(int value) => [value].first;\n';
      final violations = await violationsOf(rule, source);

      expect(violations, [
        isViolationOf(rule.name, rangeOfText(source, '[value].first')),
      ]);
      expect(violations.single.message, rule.message);
      expect(violations.single.howToFix, rule.howToFix);
    });

    test('last and single of a list or a set, in brackets, and a spread of '
        'one into a list and a set', () async {
      await expectReported(
        '''
List<int> all(int value, List<int> others) => [
  ([value]).last,
  {value}.single,
  ...[value],
  ...others,
];

Set<int> some(int value) => {...{value}};
''',
        ['([value]).last', '{value}.single', '...[value]', '...{value}'],
      );
    });
  });

  group('one_element_collection_read_back is silent for', () {
    test('a literal of several elements, a literal that is the value made, '
        'and other members of a literal of one element', () async {
      await expectReported('''
int pick(int a, int b) => [a, b].first;
List<int> one(int value) => [value];
bool empty(int value) => [value].isEmpty;
int count(int value) => [value].length;
''', []);
    });

    test('a literal with type arguments, which gives the element a type of '
        'its own', () async {
      await expectReported('''
num widen(int value) => <num>[value].first;
List<num> spread(int value) => [...<num>[value]];
''', []);
    });

    test('an element that is a spread, an if or a for, and a spread with '
        '...?', () async {
      await expectReported('''
int first(List<int> values) => [...values].first;
List<int> some(bool on, int value, List<int>? more) => [
  ...[if (on) value],
  ...[for (final item in more ?? const <int>[]) item],
  ...?[value],
];
''', []);
    });

    test('a map spread into a map', () async {
      await expectReported('''
Map<String, int> merged(int value) => {...{'one': value}};
''', []);
    });
  });

  group("the fix of one_element_collection_read_back in assay's engine", () {
    test('writes the element in the place of the reading and of the '
        'spread', () async {
      expect(
        await fixedSource(rule, '''
int first(int value) => [value].first;
List<int> all(int value, List<int> others) => [...[value * 2], ...others];
'''),
        '''
int first(int value) => value;
List<int> all(int value, List<int> others) => [value * 2, ...others];
''',
      );
    });

    test('writes brackets where the place needs them, and none where it '
        'does not', () async {
      expect(
        await fixedSource(rule, '''
bool even(int a, int b) => [a + b].first.isEven;
int sum(int a, int b) => [a + b].single;
'''),
        '''
bool even(int a, int b) => (a + b).isEven;
int sum(int a, int b) => a + b;
''',
      );
    });

    test('is not offered where a comment stands in the literal', () async {
      const source = 'int first(int value) => [value /* only */].first;\n';
      expect(await violationsOf(rule, source), hasLength(1));
      expect(await fixedSource(rule, source), source);
    });
  });
}
