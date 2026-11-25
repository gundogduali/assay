import 'package:assay/assay.dart';
import 'package:test/test.dart';

import '../support/rule_harness.dart';
import '../support/text_places.dart';

void main() {
  const rule = FoldableNegation();

  /// Asserts that the rule reports [source] exactly at [texts], each the
  /// first appearance of its text.
  Future<void> expectReported(String source, List<String> texts) async {
    expect(await violationsOf(rule, source), [
      for (final text in texts)
        isViolationOf(rule.name, rangeOfText(source, text)),
    ]);
  }

  group('foldable_negation declares', () {
    test('that it is an advisory Dart rule whose lowest preset is '
        'recommended, with a fix and without rule parameters of its own', () {
      expect(rule.name, 'foldable_negation');
      expect(rule.tier, Tier.advisory);
      expect(rule.scope, RuleScope.dart);
      expect(rule.lowestPreset, Preset.recommended);
      expect(rule.fix.description, 'Write it without the negation');
      expect(rule.parameterSchema.own, isEmpty);
    });

    test('a message and a how-to-fix text of one line each, and the address '
        'of its documentation page', () {
      expect(rule.message, isNot(contains('\n')));
      expect(rule.howToFix, isNot(contains('\n')));
      expect(rule.documentationAddress.pathSegments.last, rule.name);
    });
  });

  group('foldable_negation reports', () {
    test('a negated ==, at the negation, with the message and the how-to-fix '
        'text of the rule', () async {
      const source = 'bool differ(int a, int b) => !(a == b);\n';
      final violations = await violationsOf(rule, source);

      expect(violations, [
        isViolationOf(rule.name, rangeOfText(source, '!(a == b)')),
      ]);
      expect(violations.single.message, rule.message);
      expect(violations.single.howToFix, rule.howToFix);
    });

    test('a negated !=, a negated is!, a double ! on a bool, and the outer '
        'two of three', () async {
      await expectReported(
        '''
bool same(Object a, Object b) => !(a != b);
bool isText(Object value) => !(value is! String);
bool plain(bool ready) => !!ready;
bool flipped(bool ready) => !!!ready;
''',
        ['!(a != b)', '!(value is! String)', '!!ready', '!!!ready'],
      );
    });
  });

  group('foldable_negation is silent for', () {
    test('a negated is, which the SDK lint prefer_is_not_operator '
        'reports', () async {
      await expectReported('''
bool notText(Object value) => !(value is String);
''', []);
    });

    test('a double ! on a dynamic value, whose first ! checks that it is a '
        'bool', () async {
      await expectReported('''
bool check(dynamic value) => !!value;
''', []);
    });

    test('a negated comparison of order, which NaN makes no opposite of the '
        'other, and a negated && or ||', () async {
      await expectReported('''
bool small(double ratio) => !(ratio < 1);
bool neither(bool a, bool b) => !(a || b);
bool notBoth(bool a, bool b) => !(a && b);
bool single(bool a) => !a;
''', []);
    });
  });

  group("the fix of foldable_negation in assay's engine", () {
    test('writes the opposite operator, or the value without the two '
        'negations', () async {
      expect(
        await fixedSource(rule, '''
bool differ(int a, int b) => !(a == b);
bool same(int a, int b) => !(a != b);
bool isText(Object value) => !(value is! String);
bool plain(bool ready) => !!ready;
bool flipped(bool ready) => !!!ready;
'''),
        '''
bool differ(int a, int b) => a != b;
bool same(int a, int b) => a == b;
bool isText(Object value) => value is String;
bool plain(bool ready) => ready;
bool flipped(bool ready) => !ready;
''',
      );
    });

    test('writes brackets where the place needs them, and none where it '
        'does not', () async {
      expect(
        await fixedSource(rule, '''
bool both(int a, int b, bool c) => !(a == b) == c;
bool also(int a, int b, bool c) => !(a == b) && c;
'''),
        '''
bool both(int a, int b, bool c) => (a != b) == c;
bool also(int a, int b, bool c) => a != b && c;
''',
      );
    });

    test('is not offered where a comment stands in the negation', () async {
      const source = 'bool differ(int a, int b) => !(a /* left */ == b);\n';
      expect(await violationsOf(rule, source), hasLength(1));
      expect(await fixedSource(rule, source), source);
    });
  });
}
