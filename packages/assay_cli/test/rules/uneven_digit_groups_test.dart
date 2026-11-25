import 'package:assay/assay.dart';
import 'package:test/test.dart';

import '../support/rule_harness.dart';
import '../support/text_places.dart';

void main() {
  const rule = UnevenDigitGroups();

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

  group('uneven_digit_groups declares', () {
    test('that it is an advisory Dart rule whose lowest preset is '
        'strict, without a fix and without rule parameters of its own', () {
      expect(rule.name, 'uneven_digit_groups');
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

  group('uneven_digit_groups reports', () {
    test(
      'an integer whose last group is shorter than the one before, at the '
      'literal, with the message and the how-to-fix text of the rule',
      () async {
        const source = 'const price = 1_000_00;\n';
        final violations = await violationsOf(rule, source);

        expect(violations, [
          isViolationOf(rule.name, rangeOfText(source, '1_000_00')),
        ]);
        expect(violations.single.message, rule.message);
        expect(violations.single.howToFix, rule.howToFix);
      },
    );

    test(
      'a first group longer than the others, groups of a hexadecimal '
      'number, uneven groups after the point, and a grouping by lakhs',
      () async {
        await expectReported(
          '''
const a = 1000_000;
const b = 0xFF_FF_FFF;
const c = 3.141_59_2;
const d = 10_00_000;
const e = 10_0.5;
''',
          [
            ('1000_000', '1000_000'),
            ('0xFF_FF_FFF', '0xFF_FF_FFF'),
            ('3.141_59_2', '3.141_59_2'),
            ('10_00_000', '10_00_000'),
            ('10_0.5', '10_0.5'),
          ],
        );
      },
    );
  });

  group('uneven_digit_groups is silent for', () {
    test('even groups before and after the point, a shorter first group, a '
        'shorter last group after the point, an exponent, a run of '
        'separators, and numbers without separators', () async {
      await expectReported('''
const a = 1_000_000;
const b = 12_345;
const c = 0xFFFF_FFFF;
const d = 0xE_FF;
const e = 1_000.000_1;
const f = 1.123_456_78;
const g = 1_000e1_0;
const h = 1__000;
const i = 100000;
const j = 1.5;
''', []);
    });
  });
}
