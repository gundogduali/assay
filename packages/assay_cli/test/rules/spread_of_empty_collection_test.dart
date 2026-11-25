import 'package:assay/assay.dart';
import 'package:test/test.dart';

import '../support/rule_harness.dart';
import '../support/text_places.dart';

void main() {
  const rule = SpreadOfEmptyCollection();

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

  group('spread_of_empty_collection declares', () {
    test('that it is an advisory Dart rule whose lowest preset is '
        'recommended, with a fix and without rule parameters of its own', () {
      expect(rule.name, 'spread_of_empty_collection');
      expect(rule.tier, Tier.advisory);
      expect(rule.scope, RuleScope.dart);
      expect(rule.lowestPreset, Preset.recommended);
      expect(rule.fix.description, 'Delete the spread');
      expect(rule.parameterSchema.own, isEmpty);
    });

    test('a message and a how-to-fix text of one line each, and the address '
        'of its documentation page', () {
      expect(rule.message, isNot(contains('\n')));
      expect(rule.howToFix, isNot(contains('\n')));
      expect(rule.documentationAddress.pathSegments.last, rule.name);
    });
  });

  group('spread_of_empty_collection reports', () {
    test('a spread of an empty list literal, at the spread, with the message '
        'and the how-to-fix text of the rule', () async {
      const source = '''
List<int> items(List<int> base) => [...base, ...[]];
''';
      final violations = await violationsOf(rule, source);

      expect(violations, [
        isViolationOf(rule.name, rangeOfText(source, '...[]')),
      ]);
      expect(violations.single.message, rule.message);
      expect(violations.single.howToFix, rule.howToFix);
    });

    test(
      'a spread of a typed, a const, a set and a map literal without '
      'elements, of null with ...?, in brackets, and in an if element',
      () async {
        await expectReported(
          '''
void build(bool wide, List<int> base) {
  final a = <int>[...<int>[], ...const [], ...?null, ...([])];
  final b = <int>{...{}};
  final c = <String, int>{...{}};
  final d = <int>[if (wide) ...base else ...[]];
  print([a, b, c, d]);
}
''',
          [
            ('...<int>[]', '...<int>[]'),
            ('...const []', '...const []'),
            ('...?null', '...?null'),
            ('...([])', '...([])'),
            ('...{}', '<int>{...{}}'),
            ('...{}', '<String, int>{...{}}'),
            ('...[]', 'else ...[]'),
          ],
        );
      },
    );
  });

  group('spread_of_empty_collection is silent for', () {
    test('a spread of a literal with elements, of a value that may be '
        'empty, of an empty constructor, and of null without ...?', () async {
      await expectReported('''
void build(List<int> base, List<int>? spare) {
  final a = <int>[...[1], ...base, ...?spare, ...List<int>.empty()];
  final b = <int>{...{2}};
  print([a, b]);
}
''', []);
    });
  });

  group("the fix of spread_of_empty_collection in assay's engine", () {
    test('deletes the spread with its comma, and an else with the spread, in '
        'a literal with type arguments', () async {
      expect(
        await fixedSource(rule, '''
List<int> items(bool wide, List<int> base) => <int>[
  ...[],
  ...base,
  if (wide) ...base else ...[],
  ...<int>[],
];
List<int> last(List<int> base) => <int>[...base, ...[]];
List<int> alone() => <int>[...[]];
'''),
        '''
List<int> items(bool wide, List<int> base) => <int>[
  ...base,
  if (wide) ...base,
];
List<int> last(List<int> base) => <int>[...base];
List<int> alone() => <int>[];
''',
      );
    });

    test('is not offered in a literal without type arguments, whose type the '
        'spread takes part in inferring, in the first branch of an if and '
        'in a for, nor where a comment stands in what it deletes', () async {
      const source = '''
void build(bool wide, List<int> base) {
  final a = [1, ...[]];
  final b = <int>[if (wide) ...[] else ...base];
  final c = <int>[for (final _ in base) ...[]];
  final d = <int>[1, /* none */ ...[]];
  print([a, b, c, d]);
}
''';
      expect(await violationsOf(rule, source), hasLength(4));
      expect(await fixedSource(rule, source), source);
    });
  });
}
