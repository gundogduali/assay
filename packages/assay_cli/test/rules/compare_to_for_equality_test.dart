import 'package:assay/assay.dart';
import 'package:test/test.dart';

import '../support/rule_harness.dart';
import '../support/text_places.dart';

void main() {
  const rule = CompareToForEquality();

  /// Asserts that the rule reports [source] exactly at [texts], each the
  /// first appearance of its text.
  Future<void> expectReported(String source, List<String> texts) async {
    expect(await violationsOf(rule, source), [
      for (final text in texts)
        isViolationOf(rule.name, rangeOfText(source, text)),
    ]);
  }

  group('compare_to_for_equality declares', () {
    test('that it is an advisory Dart rule whose lowest preset is '
        'recommended, with a fix and without rule parameters of its own', () {
      expect(rule.name, 'compare_to_for_equality');
      expect(rule.tier, Tier.advisory);
      expect(rule.scope, RuleScope.dart);
      expect(rule.lowestPreset, Preset.recommended);
      expect(rule.fix.description, 'Compare with == or !=');
      expect(rule.parameterSchema.own, isEmpty);
    });

    test('a message and a how-to-fix text of one line each, and the address '
        'of its documentation page', () {
      expect(rule.message, isNot(contains('\n')));
      expect(rule.howToFix, isNot(contains('\n')));
      expect(rule.documentationAddress.pathSegments.last, rule.name);
    });
  });

  group('compare_to_for_equality reports', () {
    test('compareTo of two strings tested against zero, at the comparison, '
        'with the message and the how-to-fix text of the rule', () async {
      const source = '''
bool same(String a, String b) => a.compareTo(b) == 0;
''';
      final violations = await violationsOf(rule, source);

      expect(violations, [
        isViolationOf(rule.name, rangeOfText(source, 'a.compareTo(b) == 0')),
      ]);
      expect(violations.single.message, rule.message);
      expect(violations.single.howToFix, rule.howToFix);
    });

    test('!= 0, a zero on the left, an int, a BigInt and a call in '
        'brackets', () async {
      await expectReported(
        '''
bool differ(String a, String b) => a.compareTo(b) != 0;
bool left(int a, int b) => 0 == a.compareTo(b);
bool big(BigInt a, BigInt b) => (a.compareTo(b)) == 0;
''',
        ['a.compareTo(b) != 0', '0 == a.compareTo(b)', '(a.compareTo(b)) == 0'],
      );
    });
  });

  group('compare_to_for_equality is silent for', () {
    test('a comparison of order, and a comparison with a number other than '
        'zero', () async {
      await expectReported('''
bool before(String a, String b) => a.compareTo(b) < 0;
bool after(int a, int b) => a.compareTo(b) > 0;
bool one(int a, int b) => a.compareTo(b) == 1;
''', []);
    });

    test('a double, a num, a DateTime and a Duration, whose == says '
        'something else or may be overridden', () async {
      await expectReported('''
bool doubles(double a, double b) => a.compareTo(b) == 0;
bool numbers(num a, num b) => a.compareTo(b) == 0;
bool times(DateTime a, DateTime b) => a.compareTo(b) == 0;
bool spans(Duration a, Duration b) => a.compareTo(b) == 0;
''', []);
    });

    test('an int compared with a num or a double', () async {
      await expectReported('''
bool mixed(int a, num b) => a.compareTo(b) == 0;
bool real(int a, double b) => a.compareTo(b) == 0;
''', []);
    });

    test(
      'a compareTo of a class of the code itself, and one after ?.',
      () async {
        await expectReported('''
class Version implements Comparable<Version> {
  const Version(this.major);
  final int major;
  @override
  int compareTo(Version other) => major.compareTo(other.major);
}

bool same(Version a, Version b) => a.compareTo(b) == 0;
bool maybe(String? a, String b) => a?.compareTo(b) == 0;
''', []);
      },
    );
  });

  group("the fix of compare_to_for_equality in assay's engine", () {
    test('writes == or != with the receiver and the argument', () async {
      expect(
        await fixedSource(rule, '''
bool same(String a, String b) => a.compareTo(b) == 0;
bool differ(int a, int b) => 0 != a.compareTo(b);
'''),
        '''
bool same(String a, String b) => a == b;
bool differ(int a, int b) => a != b;
''',
      );
    });

    test('writes brackets around an argument that binds less tightly, and '
        'around the comparison where its place needs them', () async {
      expect(
        await fixedSource(rule, '''
bool same(String a, String? b, String c) => a.compareTo(b ?? c) == 0;
bool both(String a, String b, bool c) => (a.compareTo(b) == 0) == c;
'''),
        '''
bool same(String a, String? b, String c) => a == (b ?? c);
bool both(String a, String b, bool c) => (a == b) == c;
''',
      );
    });

    test('is not offered where a comment stands in the comparison', () async {
      const source = '''
bool same(String a, String b) => a.compareTo(b) /* equal */ == 0;
''';
      expect(await violationsOf(rule, source), hasLength(1));
      expect(await fixedSource(rule, source), source);
    });
  });
}
