import 'package:assay/assay.dart';
import 'package:test/test.dart';

import '../support/rule_harness.dart';
import '../support/text_places.dart';

void main() {
  const rule = RemainderForWrapping();

  /// Asserts that the rule reports [source] exactly at [texts], each the
  /// first appearance of its text.
  Future<void> expectReported(String source, List<String> texts) async {
    expect(await violationsOf(rule, source), [
      for (final text in texts)
        isViolationOf(rule.name, rangeOfText(source, text)),
    ]);
  }

  group('remainder_for_wrapping declares', () {
    test('that it is an advisory Dart rule whose lowest preset is '
        'recommended, with a fix and without rule parameters of its own', () {
      expect(rule.name, 'remainder_for_wrapping');
      expect(rule.tier, Tier.advisory);
      expect(rule.scope, RuleScope.dart);
      expect(rule.lowestPreset, Preset.recommended);
      expect(rule.fix.description, "Use '%'");
      expect(rule.parameterSchema.own, isEmpty);
    });

    test('a message and a how-to-fix text of one line each, and the address '
        'of its documentation page', () {
      expect(rule.message, isNot(contains('\n')));
      expect(rule.howToFix, isNot(contains('\n')));
      expect(rule.documentationAddress.pathSegments.last, rule.name);
    });
  });

  group('remainder_for_wrapping reports', () {
    test('a remainder of an int that a subtraction gives, at the call, with '
        'the message and the how-to-fix text of the rule', () async {
      const source = '''
String previous(List<String> pages, int index) =>
    pages[(index - 1).remainder(pages.length)];
''';
      final violations = await violationsOf(rule, source);

      expect(violations, [
        isViolationOf(
          rule.name,
          rangeOfText(source, '(index - 1).remainder(pages.length)'),
        ),
      ]);
      expect(violations.single.message, rule.message);
      expect(violations.single.howToFix, rule.howToFix);
    });

    test('a negation, a num, and a receiver in two pairs of '
        'brackets', () async {
      await expectReported(
        '''
void step(int index, num offset, int count) {
  print((-index).remainder(count));
  print((offset - count).remainder(count));
  print(((index - 2)).remainder(count));
}
''',
        [
          '(-index).remainder(count)',
          '(offset - count).remainder(count)',
          '((index - 2)).remainder(count)',
        ],
      );
    });

    test('a remainder compared with a value other than 0, which a negative '
        'remainder misses', () async {
      await expectReported(
        '''
bool isOdd(int a, int b) => (a - b).remainder(2) == 1;

bool isLast(int index, int count) => (index - 1).remainder(count) != count - 1;
''',
        ['(a - b).remainder(2)', '(index - 1).remainder(count)'],
      );
    });
  });

  group('remainder_for_wrapping does not report', () {
    test('a remainder of a sum, of a variable, of a double, a % and the '
        'negation of a remainder', () async {
      await expectReported('''
void step(int index, double price, int count) {
  print((index + 1).remainder(count));
  print(index.remainder(count));
  print((price - 1).remainder(count));
  print((index - 1) % count);
  print(-index.remainder(count));
}
''', []);
    });

    test('a remainder compared with 0 by == or !=, a test of divisibility or '
        'of parity, whatever its sign', () async {
      await expectReported('''
bool isEven(int a, int b) => (a - b).remainder(2) == 0;

bool isOdd(int a, int b) => ((a - b).remainder(2)) != 0;

bool fits(int total, int used, int size) =>
    0 == (total - used).remainder(size);
''', []);
    });
  });

  group("the fix of remainder_for_wrapping in assay's engine", () {
    test("writes '%', with the divisor in brackets where it binds as loosely "
        'as % or more, and the whole in brackets where its place binds more '
        'tightly, which an index does not', () async {
      expect(
        await fixedSource(rule, '''
void step(List<String> pages, int index, int count) {
  print(pages[(index - 1).remainder(pages.length)]);
  print((index - 1).remainder(count + 1));
  print((index - 1).remainder(count * 2));
  print(2 * (index - 1).remainder(count));
  print((-index).remainder(count).abs());
}
'''),
        '''
void step(List<String> pages, int index, int count) {
  print(pages[(index - 1) % pages.length]);
  print((index - 1) % (count + 1));
  print((index - 1) % (count * 2));
  print(2 * ((index - 1) % count));
  print(((-index) % count).abs());
}
''',
      );
    });

    test('is not offered where a comment stands in the call', () async {
      const source = '''
int previous(int index, int count) =>
    (index - 1).remainder(/* pages */ count);
''';
      expect(await fixedSource(rule, source), source);
    });
  });

  group("remainder_for_wrapping, in assay's engine,", () {
    test('is silenced by a suppression that names it by its name alone, '
        'with its justification', () async {
      const source = '''
void step(int index, int count) {
  // The sign is kept on purpose: a negative offset moves back.
  // ignore: remainder_for_wrapping
  print((index - 1).remainder(count));
  print((index - 1).remainder(count));
}
''';
      expect(await violationsOf(rule, source), [
        isViolationOf(
          rule.name,
          rangeOfText(source, '(index - 1).remainder(count)', occurrence: 1),
        ),
      ]);
    });
  });
}
