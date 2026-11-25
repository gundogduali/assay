import 'package:assay/assay.dart';
import 'package:test/test.dart';

import '../support/rule_harness.dart';
import '../support/text_places.dart';

void main() {
  const rule = ShorthandInsideShorthand();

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

  group('shorthand_inside_shorthand declares', () {
    test('that it is an advisory Dart rule whose lowest preset is '
        'strict, without a fix and without rule parameters of its own', () {
      expect(rule.name, 'shorthand_inside_shorthand');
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

  /// The types the shorthands of the tests stand for.
  const types = '''
class Radius {
  const Radius.circular(this.size);
  final double size;
  static const zero = Radius.circular(0);
  static Radius parse(String text) => Radius.circular(double.parse(text));
}

class Corners {
  const Corners.all(this.radius);
  final Radius radius;
  static Corners only({Radius left = Radius.zero}) => Corners.all(left);
  static Corners lazy(Radius Function() make) => Corners.all(make());
}
''';

  group('shorthand_inside_shorthand reports', () {
    test('a shorthand constructor call as an argument of a shorthand call, '
        'at the inner call, with the message and the how-to-fix text of the '
        'rule', () async {
      const source = '${types}Corners round() => .all(.circular(8));\n';
      final violations = await violationsOf(rule, source);

      expect(violations, [
        isViolationOf(rule.name, rangeOfText(source, '.circular(8)')),
      ]);
      expect(violations.single.message, rule.message);
      expect(violations.single.howToFix, rule.howToFix);
    });

    test(
      'a shorthand method call as a named argument, and one in brackets',
      () async {
        await expectReported(
          '''
${types}Corners left(String text) => .only(left: .parse(text));
Corners round() => .all((.circular(2)));
''',
          [
            ('.parse(text)', 'left: .parse(text)'),
            ('.circular(2)', '(.circular(2))'),
          ],
        );
      },
    );
  });

  group('shorthand_inside_shorthand is silent for', () {
    test('a shorthand that only names a value, one level of shorthand, a '
        'shorthand inside a function literal, and a shorthand passed to a '
        'call written out', () async {
      await expectReported('''
${types}Corners plain() => .all(.zero);
Corners outer() => .all(Radius.circular(8));
Corners inner() => Corners.all(.circular(8));
Corners later() => .lazy(() => .circular(1));
''', []);
    });
  });
}
