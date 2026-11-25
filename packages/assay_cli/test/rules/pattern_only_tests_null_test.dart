import 'package:assay/assay.dart';
import 'package:test/test.dart';

import '../support/rule_harness.dart';
import '../support/text_places.dart';

void main() {
  const rule = PatternOnlyTestsNull();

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

  group('pattern_only_tests_null declares', () {
    test('that it is an advisory Dart rule whose lowest preset is '
        'recommended, with a fix and without rule parameters of its own', () {
      expect(rule.name, 'pattern_only_tests_null');
      expect(rule.tier, Tier.advisory);
      expect(rule.scope, RuleScope.dart);
      expect(rule.lowestPreset, Preset.recommended);
      expect(rule.fix.description, 'Compare with null');
      expect(rule.parameterSchema.own, isEmpty);
    });

    test('a message and a how-to-fix text of one line each, and the address '
        'of its documentation page', () {
      expect(rule.message, isNot(contains('\n')));
      expect(rule.howToFix, isNot(contains('\n')));
      expect(rule.documentationAddress.pathSegments.last, rule.name);
    });
  });

  group('pattern_only_tests_null reports', () {
    test('an if-case of != null, at the case clause, with the message and '
        'the how-to-fix text of the rule', () async {
      const source = '''
int lengthOf(String? name) {
  if (name case != null) return name.length;
  return 0;
}
''';
      final violations = await violationsOf(rule, source);

      expect(violations, [
        isViolationOf(rule.name, rangeOfText(source, 'case != null')),
      ]);
      expect(violations.single.message, rule.message);
      expect(violations.single.howToFix, rule.howToFix);
    });

    test('a null-check wildcard, with a keyword too, == null, a null '
        'constant, a pattern in brackets and an if element', () async {
      await expectReported(
        '''
List<int> sizes(int? first, int? second, int? third, int? fourth) {
  if (first case _?) print(first);
  if (second case final _?) print(second);
  if (third case == null) return [];
  if (fourth case null) return [];
  if (first case (!= null)) print(first);
  return [if (second case _?) second];
}
''',
        [
          ('case _?', 'if (first case _?)'),
          ('case final _?', 'case final _?'),
          ('case == null', 'case == null'),
          ('case null', 'case null)'),
          ('case (!= null)', 'case (!= null)'),
          ('case _?', 'if (second case _?) second'),
        ],
      );
    });
  });

  group('pattern_only_tests_null is silent for', () {
    test('a pattern that binds a name, tests a type, compares with another '
        'value, and a case with a when clause', () async {
      await expectReported('''
void describe(Object? value, int? count) {
  if (value case final bound?) print(bound);
  if (value case int _?) print(value);
  if (count case != 0) print(count);
  if (count case _? when value != null) print(count);
  if (value case const (null)) print(value);
}
''', []);
    });

    test(
      'the cases of a switch statement and of a switch expression',
      () async {
        await expectReported('''
String describe(int? count) {
  switch (count) {
    case != null:
      return 'some';
    case _:
      break;
  }
  return switch (count) {
    _? => 'some',
    null => 'none',
  };
}
''', []);
      },
    );
  });

  group("the fix of pattern_only_tests_null in assay's engine", () {
    test('writes the comparison with null in place of the value and its '
        'case clause', () async {
      expect(
        await fixedSource(rule, '''
List<int> sizes(int? first, int? second, int? third) {
  if (first case _?) print(first);
  if (second case == null) return [];
  if (third case null) return [];
  return [if (first case != null) first];
}
'''),
        '''
List<int> sizes(int? first, int? second, int? third) {
  if (first != null) print(first);
  if (second == null) return [];
  if (third == null) return [];
  return [if (first != null) first];
}
''',
      );
    });

    test('puts a value that binds more loosely than a comparison in '
        'brackets, and is not offered where a comment stands in the '
        'pattern', () async {
      expect(
        await fixedSource(rule, '''
bool known(int? first, int? second) {
  if (first ?? second case != null) return true;
  return false;
}
'''),
        '''
bool known(int? first, int? second) {
  if ((first ?? second) != null) return true;
  return false;
}
''',
      );
      const commented = '''
bool known(int? first) {
  if (first case /* any */ _?) return true;
  return false;
}
''';
      expect(await violationsOf(rule, commented), hasLength(1));
      expect(await fixedSource(rule, commented), commented);
    });
  });
}
