import 'package:assay/assay.dart';
import 'package:test/test.dart';

import '../support/rule_harness.dart';
import '../support/text_places.dart';

void main() {
  const rule = NamedPositionalRecordField();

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

  group('named_positional_record_field declares', () {
    test('that it is an advisory Dart rule whose lowest preset is '
        'strict, with a fix and without rule parameters of its own', () {
      expect(rule.name, 'named_positional_record_field');
      expect(rule.tier, Tier.advisory);
      expect(rule.scope, RuleScope.dart);
      expect(rule.lowestPreset, Preset.strict);
      expect(rule.fix.description, 'Delete the name');
      expect(rule.parameterSchema.own, isEmpty);
    });

    test('a message and a how-to-fix text of one line each, and the address '
        'of its documentation page', () {
      expect(rule.message, isNot(contains('\n')));
      expect(rule.howToFix, isNot(contains('\n')));
      expect(rule.documentationAddress.pathSegments.last, rule.name);
    });
  });

  group('named_positional_record_field reports', () {
    test('the name of a positional field of a record type, at the name, '
        'with the message and the how-to-fix text of the rule', () async {
      const source = '''
(int count, String) tally() => (1, 'a');
''';
      final violations = await violationsOf(rule, source);

      expect(violations, [
        isViolationOf(rule.name, rangeOfText(source, 'count')),
      ]);
      expect(violations.single.message, rule.message);
      expect(violations.single.howToFix, rule.howToFix);
    });

    test('each named positional field, beside named fields, in a typedef, '
        'a parameter, a type argument and a nullable record', () async {
      await expectReported(
        '''
typedef Span = (int start, int end, {String label});

void show(List<(String key, int)> pairs, (bool ok, String? why)? result) {}
''',
        [
          ('start', 'int start'),
          ('end', 'int end'),
          ('key', 'String key'),
          ('ok', 'bool ok'),
          ('why', 'String? why'),
        ],
      );
    });
  });

  group('named_positional_record_field is silent for', () {
    test('named fields, positional fields without names, record values and '
        'record patterns', () async {
      await expectReported('''
({int count, String label}) tally() => (count: 1, label: 'a');

(int, String) pair() => (1, 'a');

int read() {
  final (count, label) = pair();
  return count + label.length;
}
''', []);
    });
  });

  group("the fix of named_positional_record_field in assay's engine", () {
    test('deletes each name with the space before it', () async {
      expect(
        await fixedSource(rule, '''
(int count, String label, {bool ok}) tally() => (1, 'a', ok: true);
'''),
        '''
(int, String, {bool ok}) tally() => (1, 'a', ok: true);
''',
      );
    });

    test('is not offered where a comment stands before the name', () async {
      const source = '''
(int /* how many */ count, String) tally() => (1, 'a');
''';
      expect(await violationsOf(rule, source), hasLength(1));
      expect(await fixedSource(rule, source), source);
    });
  });
}
