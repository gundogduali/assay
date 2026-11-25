import 'package:assay/assay.dart';
import 'package:test/test.dart';

import '../support/rule_harness.dart';
import '../support/text_places.dart';

void main() {
  const rule = EmptyEnumConstantArguments();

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

  group('empty_enum_constant_arguments declares', () {
    test('that it is an advisory Dart rule whose lowest preset is '
        'recommended, with a fix and without rule parameters of its own', () {
      expect(rule.name, 'empty_enum_constant_arguments');
      expect(rule.tier, Tier.advisory);
      expect(rule.scope, RuleScope.dart);
      expect(rule.lowestPreset, Preset.recommended);
      expect(rule.fix.description, 'Delete the empty brackets');
      expect(rule.parameterSchema.own, isEmpty);
    });

    test('a message and a how-to-fix text of one line each, and the address '
        'of its documentation page', () {
      expect(rule.message, isNot(contains('\n')));
      expect(rule.howToFix, isNot(contains('\n')));
      expect(rule.documentationAddress.pathSegments.last, rule.name);
    });
  });

  group('empty_enum_constant_arguments reports', () {
    test('a value with empty brackets, at the brackets, with the message and '
        'the how-to-fix text of the rule', () async {
      const source = 'enum Side { left(), right }\n';
      final violations = await violationsOf(rule, source);

      expect(violations, [isViolationOf(rule.name, rangeOfText(source, '()'))]);
      expect(violations.single.message, rule.message);
      expect(violations.single.howToFix, rule.howToFix);
    });

    test('empty brackets of an enum whose constructor has optional '
        'parameters', () async {
      await expectReported(
        '''
enum Size {
  small(),
  large(width: 2);

  const Size({this.width = 1});

  final int width;
}
''',
        [('()', 'small()')],
      );
    });
  });

  group('empty_enum_constant_arguments is silent for', () {
    test('a value that names a constructor, one with type arguments, and one '
        'with arguments, also where they are the defaults', () async {
      await expectReported('''
enum Size<T> {
  small.named(),
  medium<int>(),
  large(width: 1);

  const Size({this.width = 1});
  const Size.named() : width = 0;

  final int width;
}
''', []);
    });
  });

  group("the fix of empty_enum_constant_arguments in assay's engine", () {
    test('deletes the brackets', () async {
      expect(
        await fixedSource(rule, 'enum Side { left(), right() }\n'),
        'enum Side { left, right }\n',
      );
    });

    test('is not offered where a comment stands in the brackets', () async {
      const source = 'enum Side { left(/* none */), right }\n';
      expect(await violationsOf(rule, source), hasLength(1));
      expect(await fixedSource(rule, source), source);
    });
  });
}
