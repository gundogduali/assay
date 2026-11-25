import 'package:assay/assay.dart';
import 'package:test/test.dart';

import '../support/rule_harness.dart';
import '../support/text_places.dart';

void main() {
  const rule = GetterRenamesRepresentation();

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

  group('getter_renames_representation declares', () {
    test('that it is an advisory Dart rule whose lowest preset is '
        'strict, without a fix and without rule parameters of its own', () {
      expect(rule.name, 'getter_renames_representation');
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

  group('getter_renames_representation reports', () {
    test('a getter that gives back the public representation field, at its '
        'name, with the message and the how-to-fix text of the rule', () async {
      const source = '''
extension type Meters(int value) {
  int get meters => value;
}
''';
      final violations = await violationsOf(rule, source);

      expect(violations, [
        isViolationOf(
          rule.name,
          rangeOfText(source, 'meters', inside: 'get meters'),
        ),
      ]);
      expect(violations.single.message, rule.message);
      expect(violations.single.howToFix, rule.howToFix);
    });

    test('a getter with a block body, one without a written type, and one '
        'that reads the field in brackets', () async {
      await expectReported(
        '''
extension type Name(String text) {
  String get asText {
    return text;
  }

  get raw => text;

  String get wrapped => (text);
}
''',
        [
          ('asText', 'get asText'),
          ('raw', 'get raw'),
          ('wrapped', 'get wrapped'),
        ],
      );
    });
  });

  group('getter_renames_representation is silent for', () {
    test('a private representation field with a public getter, a getter of '
        'another type, a getter that computes, and the field itself', () async {
      await expectReported('''
extension type Id._(String _text) {
  String get text => _text;
}

extension type Meters(int value) {
  num get asNumber => value;
  int get doubled => value * 2;
  String get label => value.toString();
}
''', []);
    });

    test('a getter with an annotation, a static getter, a method, and a '
        'getter that an implemented type declares', () async {
      await expectReported('''
class Leaf {
  Leaf get self => this;
}

extension type Box(Leaf leaf) implements Leaf {
  @Deprecated('Use leaf')
  Leaf get node => leaf;

  static int get zero => 0;

  Leaf read() => leaf;

  Leaf get self => leaf;
}
''', []);
    });
  });
}
