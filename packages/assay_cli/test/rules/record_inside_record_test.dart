import 'package:assay/assay.dart';
import 'package:test/test.dart';

import '../support/rule_harness.dart';
import '../support/text_places.dart';

void main() {
  const rule = RecordInsideRecord();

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

  group('record_inside_record declares', () {
    test('that it is an advisory Dart rule whose lowest preset is '
        'strict, without a fix and without rule parameters of its own', () {
      expect(rule.name, 'record_inside_record');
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

  group('record_inside_record reports', () {
    test('a record type with a field of a record type, at the outer type, '
        'with the message and the how-to-fix text of the rule', () async {
      const source = '''
(int, (String, bool)) parse() => (1, ('a', true));
''';
      final violations = await violationsOf(rule, source);

      expect(violations, [
        isViolationOf(rule.name, rangeOfText(source, '(int, (String, bool))')),
      ]);
      expect(violations.single.message, rule.message);
      expect(violations.single.howToFix, rule.howToFix);
    });

    test('a named field of a record type, a nullable inner record, one in '
        'a typedef and in a parameter, and three levels once', () async {
      await expectReported(
        '''
typedef Span = ({(int, int) range, String label});

void show((int, (int, int)?) value, (int, (int, (int, int))) deep) {}
''',
        [
          (
            '({(int, int) range, String label})',
            '({(int, int) range, String label})',
          ),
          ('(int, (int, int)?)', '(int, (int, int)?)'),
          ('(int, (int, (int, int)))', '(int, (int, (int, int)))'),
        ],
      );
    });
  });

  group('record_inside_record is silent for', () {
    test('a record type of plain fields, a record inside a type argument, '
        'an inner record named by a typedef, and a record value without a '
        'written type', () async {
      await expectReported('''
typedef Pair = (int, int);

(int, List<(int, int)>) group() => (1, [(1, 2)]);

(String, Pair) named() => ('a', (1, 2));

Object built() {
  final value = (1, (2, 3));
  return value;
}
''', []);
    });
  });
}
