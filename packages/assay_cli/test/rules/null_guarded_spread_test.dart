import 'package:assay/assay.dart';
import 'package:test/test.dart';

import '../support/rule_harness.dart';
import '../support/text_places.dart';

void main() {
  const rule = NullGuardedSpread();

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

  group('null_guarded_spread declares', () {
    test('that it is an advisory Dart rule whose lowest preset is '
        'recommended, with a fix and without rule parameters of its own', () {
      expect(rule.name, 'null_guarded_spread');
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

  group('null_guarded_spread reports', () {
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

  group('null_guarded_spread, beside the standard analysis of an SDK that '
      'reports the SDK lint use_null_aware_elements where it is on,', () {
    test('declares that lint, which reports the spread from Dart 3.12 on', () {
      expect(
        rule.reportedBySdk,
        const SdkDiagnostic.lint(
          'use_null_aware_elements',
          since: SdkRelease(3, 12),
        ),
      );
    });

    test('leaves to that lint the spread of a parameter or a local variable '
        'by its bare name, with null on either side and the test in '
        'brackets, and of a field, a static field or a variable of the '
        'library by its bare name with a !', () async {
      const source = '''
final Set<String>? everyone = {'all'};

class Tags {
  Tags(this.names);

  static final Set<String>? shared = null;

  final Set<String>? names;

  Set<String> all(Set<String>? more, Map<String, int>? counts) {
    final local = more;
    return {
      if (more != null) ...more,
      if (null != more) ...more,
      if ((more) != null) ...more,
      if (local != null) ...local,
      if (names != null) ...names!,
      if (shared != null) ...shared!,
      if (everyone != null) ...everyone!,
      ...{if (counts != null) ...counts}.keys,
    };
  }
}
''';

      expect(await violationsOf(rule, source), hasLength(8));
      expect(await violationsBesideSdk(rule, source), isEmpty);
    });

    test('reports the forms the lint leaves out: a ! after a parameter, a '
        'spread value in brackets, a value after this., and a private field '
        'that the test promotes', () async {
      const source = '''
class Tags {
  Tags(this.names, this._own);

  final Set<String>? names;

  final Set<String>? _own;

  Set<String> all(Set<String>? more) => {
    if (more != null) ...more!,
    if (more != null) ...(more),
    if (this.names != null) ...this.names!,
    if (_own != null) ..._own,
  };
}
''';

      expect(await violationsBesideSdk(rule, source), [
        for (final text in [
          'if (more != null) ...more!',
          'if (more != null) ...(more)',
          'if (this.names != null) ...this.names!',
          'if (_own != null) ..._own',
        ])
          isViolationOf(rule.name, rangeOfText(source, text)),
      ]);
    });

    test('reports every spread in a library whose language version has no '
        'null-aware elements, where the lint reports none', () async {
      const source = '''
// @dart=3.7
List<int> all(List<int>? extra) => [
  if (extra != null) ...extra,
];
''';

      expect(await violationsBesideSdk(rule, source), [
        isViolationOf(
          rule.name,
          rangeOfText(source, 'if (extra != null) ...extra'),
        ),
      ]);
    });
  });

  group('null_guarded_spread is silent for', () {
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

  group("the fix of null_guarded_spread in assay's engine", () {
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
