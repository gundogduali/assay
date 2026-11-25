import 'package:assay/assay.dart';
import 'package:test/test.dart';

import '../support/rule_harness.dart';
import '../support/text_places.dart';

void main() {
  const rule = KeywordOnWildcard();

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

  group('keyword_on_wildcard declares', () {
    test('that it is an advisory Dart rule whose lowest preset is '
        'recommended, with a fix and without rule parameters of its own', () {
      expect(rule.name, 'keyword_on_wildcard');
      expect(rule.tier, Tier.advisory);
      expect(rule.scope, RuleScope.dart);
      expect(rule.lowestPreset, Preset.recommended);
      expect(rule.fix.description, 'Delete the keyword');
      expect(rule.parameterSchema.own, isEmpty);
    });

    test('a message and a how-to-fix text of one line each, and the address '
        'of its documentation page', () {
      expect(rule.message, isNot(contains('\n')));
      expect(rule.howToFix, isNot(contains('\n')));
      expect(rule.documentationAddress.pathSegments.last, rule.name);
    });
  });

  group('keyword_on_wildcard reports', () {
    test('final before a wildcard of a case, at the keyword, with the message '
        'and the how-to-fix text of the rule', () async {
      const source = '''
String describe(Object value) {
  switch (value) {
    case final _:
      return 'any';
  }
}
''';
      final violations = await violationsOf(rule, source);

      expect(violations, [
        isViolationOf(
          rule.name,
          rangeOfText(source, 'final', inside: 'final _'),
        ),
      ]);
      expect(violations.single.message, rule.message);
      expect(violations.single.howToFix, rule.howToFix);
    });

    test('var in an if-case, a typed wildcard with final, and a keyword on '
        'a wildcard inside an object or a record pattern', () async {
      await expectReported(
        '''
class Point {
  const Point(this.x, this.y);
  final int x;
  final int y;
}

int describe(Object value, (int, int) pair) {
  if (value case var _) {}
  final kind = switch (value) {
    final int _ => 1,
    Point(x: final _) => 2,
    _ => 3,
  };
  if (pair case (var _, 1)) return 0;
  return kind;
}
''',
        [
          ('var', 'var _)'),
          ('final', 'final int _'),
          ('final', 'final _)'),
          ('var', 'var _, 1'),
        ],
      );
    });
  });

  group('keyword_on_wildcard is silent for', () {
    test('a wildcard without a keyword, a typed one without, a named '
        'variable with final, and the loop variable and the local named '
        'with an underscore, which are no patterns', () async {
      await expectReported('''
int describe(Object value, List<int> items) {
  var count = 0;
  for (final _ in items) {
    count++;
  }
  final _ = items.length;
  return switch (value) {
    int _ => 1,
    final String text => text.length,
    _ => count,
  };
}
''', []);
    });

    test('the keyword of a declaration of a pattern, which declares the '
        'variables beside the wildcard', () async {
      await expectReported('''
int first((int, int) pair) {
  final (a, _) = pair;
  var (_, b) = pair;
  b++;
  return a + b;
}
''', []);
    });
  });

  group("the fix of keyword_on_wildcard in assay's engine", () {
    test(
      'deletes the keyword with the space after it, also before a type',
      () async {
        expect(
          await fixedSource(rule, '''
int describe(Object value) => switch (value) {
  final int _ => 1,
  final _ => 2,
};
'''),
          '''
int describe(Object value) => switch (value) {
  int _ => 1,
  _ => 2,
};
''',
        );
      },
    );

    test('is not offered where a comment stands after the keyword', () async {
      const source = '''
int describe(Object value) => switch (value) {
  final /* any */ _ => 2,
};
''';
      expect(await violationsOf(rule, source), hasLength(1));
      expect(await fixedSource(rule, source), source);
    });
  });
}
