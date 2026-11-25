import 'package:assay/assay.dart';
import 'package:test/test.dart';

import '../support/rule_harness.dart';
import '../support/text_places.dart';

void main() {
  const rule = SpreadGuardedByNullTest();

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

  group('spread_guarded_by_null_test declares', () {
    test('that it is an advisory Dart rule whose lowest preset is '
        'recommended, with a fix and without rule parameters of its own', () {
      expect(rule.name, 'spread_guarded_by_null_test');
      expect(rule.tier, Tier.advisory);
      expect(rule.scope, RuleScope.dart);
      expect(rule.lowestPreset, Preset.recommended);
      expect(rule.fix.description, "Use '...?'");
      expect(rule.parameterSchema.own, isEmpty);
    });

    test('a message and a how-to-fix text of one line each, and the address '
        'of its documentation page', () {
      expect(rule.message, isNot(contains('\n')));
      expect(rule.howToFix, isNot(contains('\n')));
      expect(rule.documentationAddress.pathSegments.last, rule.name);
    });
  });

  group('spread_guarded_by_null_test reports', () {
    test(
      'an if element that spreads a parameter it tests for null, at the '
      'element, with the message and the how-to-fix text of the rule',
      () async {
        const source = '''
List<int> all(List<int>? extra) => [1, if (extra != null) ...extra];
''';
        final violations = await violationsOf(rule, source);

        expect(violations, [
          isViolationOf(
            rule.name,
            rangeOfText(source, 'if (extra != null) ...extra'),
          ),
        ]);
        expect(violations.single.message, rule.message);
        expect(violations.single.howToFix, rule.howToFix);
      },
    );

    test('null on the left, a spread with a !, a set, a map and a final '
        'field', () async {
      await expectReported(
        '''
class Tags {
  Tags(this.names);

  final Set<String>? names;

  Set<String> all(Set<String>? more, Map<String, int>? counts) {
    final table = {'a': 1, if (null != counts) ...counts!};
    return {...table.keys, if (more != null) ...more, if (names != null) ...names!};
  }
}
''',
        [
          ('if (null != counts) ...counts!', 'if (null != counts) ...counts!'),
          ('if (more != null) ...more', 'if (more != null) ...more'),
          ('if (names != null) ...names!', 'if (names != null) ...names!'),
        ],
      );
    });
  });

  group('spread_guarded_by_null_test is silent for', () {
    test('an if with an else, a null-aware spread already, an if-case, a '
        'test of another value and a test of more than null', () async {
      await expectReported('''
List<int> all(List<int>? extra, List<int>? other, List<int> fallback) => [
  if (extra != null) ...extra else ...fallback,
  ...?extra,
  if (extra case final list?) ...list,
  if (other != null) ...fallback,
  if (extra != null && extra.isNotEmpty) ...extra,
  if (extra == null) ...fallback,
  if (extra != null) extra.length,
];
''', []);
    });

    test('a value read through a getter or a call, which may give another '
        'value the second time', () async {
      await expectReported('''
class Source {
  List<int>? get latest => null;
  List<int>? next() => null;
}

List<int> all(Source source) => [
  if (source.latest != null) ...source.latest!,
  if (source.next() != null) ...source.next()!,
];
''', []);
    });
  });

  group("the fix of spread_guarded_by_null_test in assay's engine", () {
    test('writes the null-aware spread of the value, dropping a !', () async {
      expect(
        await fixedSource(rule, '''
List<int> all(List<int>? extra, List<int>? more) => [
  1,
  if (extra != null) ...extra,
  if (null != more) ...more!,
];
'''),
        '''
List<int> all(List<int>? extra, List<int>? more) => [
  1,
  ...?extra,
  ...?more,
];
''',
      );
    });

    test('is not offered where a comment stands in the element', () async {
      const source = '''
List<int> all(List<int>? extra) => [
  if (extra != null) /* the rest */ ...extra,
];
''';
      expect(await violationsOf(rule, source), hasLength(1));
      expect(await fixedSource(rule, source), source);
    });
  });
}
