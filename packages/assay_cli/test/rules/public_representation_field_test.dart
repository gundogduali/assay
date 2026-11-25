import 'package:assay/assay.dart';
import 'package:test/test.dart';

import '../support/rule_harness.dart';
import '../support/text_places.dart';

void main() {
  const rule = PublicRepresentationField();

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

  group('public_representation_field declares', () {
    test('that it is an advisory Dart rule whose lowest preset is strict, '
        'without a fix and without rule parameters of its own', () {
      expect(rule.name, 'public_representation_field');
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

  group('public_representation_field reports', () {
    test(
      'the public representation field of a public extension type, at '
      'its name, with the message and the how-to-fix text of the rule',
      () async {
        const source = '''
extension type UserId(String value) {}
''';
        final violations = await violationsOf(rule, source);

        expect(violations, [
          isViolationOf(rule.name, rangeOfText(source, 'value')),
        ]);
        expect(violations.single.message, rule.message);
        expect(violations.single.howToFix, rule.howToFix);
      },
    );

    test('a const one, one with type parameters, a named constructor, and '
        'one that implements Object only or another type of its own', () async {
      await expectReported(
        '''
extension type const Meters(double amount) {}

extension type Box<T>(List<T> items) {}

extension type Token.parse(String text) {}

extension type Count(int number) implements Object {}

extension type Base(int raw) {}

extension type Derived(int inner) implements Base {}
''',
        [
          ('amount', 'double amount'),
          ('items', 'List<T> items'),
          ('text', 'String text'),
          ('number', 'int number'),
          ('raw', 'int raw'),
          ('inner', 'int inner'),
        ],
      );
    });
  });

  group('public_representation_field is silent for', () {
    test(
      'a private representation field and a private extension type',
      () async {
        await expectReported('''
extension type UserId(String _value) {
  int get length => _value.length;
}

extension type _Secret(String value) {}

int use() => UserId('a').length + _Secret('b').value.length;
''', []);
      },
    );

    test('an extension type that implements its representation type or a '
        'supertype of it', () async {
      await expectReported('''
extension type Name(String value) implements String {}

extension type Score(int points) implements num {}

extension type Label(String text) implements Comparable<String> {}
''', []);
    });
  });
}
