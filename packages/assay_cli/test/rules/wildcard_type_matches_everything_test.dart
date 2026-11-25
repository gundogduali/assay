import 'package:assay/assay.dart';
import 'package:test/test.dart';

import '../support/rule_harness.dart';
import '../support/text_places.dart';

void main() {
  const rule = WildcardTypeMatchesEverything();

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

  group('wildcard_type_matches_everything declares', () {
    test('that it is an advisory Dart rule whose lowest preset is '
        'recommended, with a fix and without rule parameters of its own', () {
      expect(rule.name, 'wildcard_type_matches_everything');
      expect(rule.tier, Tier.advisory);
      expect(rule.scope, RuleScope.dart);
      expect(rule.lowestPreset, Preset.recommended);
      expect(rule.fix.description, 'Delete the type');
      expect(rule.parameterSchema.own, isEmpty);
    });

    test('a message and a how-to-fix text of one line each, and the address '
        'of its documentation page', () {
      expect(rule.message, isNot(contains('\n')));
      expect(rule.howToFix, isNot(contains('\n')));
      expect(rule.documentationAddress.pathSegments.last, rule.name);
    });
  });

  group('wildcard_type_matches_everything reports', () {
    test('Object? on a wildcard of a case, at the type, with the message '
        'and the how-to-fix text of the rule', () async {
      const source = '''
String describe(Object? value) {
  switch (value) {
    case int():
      return 'int';
    case Object? _:
      return 'any';
  }
}
''';
      final violations = await violationsOf(rule, source);

      expect(violations, [
        isViolationOf(
          rule.name,
          rangeOfText(source, 'Object?', inside: 'Object? _'),
        ),
      ]);
      expect(violations.single.message, rule.message);
      expect(violations.single.howToFix, rule.howToFix);
    });

    test('dynamic, Object on a value that cannot be null, the static type '
        'of the value, a supertype of it, a field of an object pattern, an '
        'element of a list and an if-case', () async {
      await expectReported(
        '''
sealed class Shape {}

final class Circle extends Shape {
  Circle(this.radius);
  final double radius;
}

final class Square extends Shape {}

int describe(Object? any, Object value, Shape shape, List<int> sizes) {
  final a = switch (any) {
    dynamic _ => 1,
  };
  final b = switch (value) {
    Object _ => 2,
  };
  final c = switch (shape) {
    Circle(radius: double _) => 3,
    Shape _ => 4,
  };
  final d = switch (sizes) {
    [int _, ...] => 5,
    _ => 6,
  };
  if (shape case final Object _) return 7;
  return a + b + c + d;
}
''',
        [
          ('dynamic', 'dynamic _'),
          ('Object', 'Object _ => 2'),
          ('double', 'double _'),
          ('Shape', 'Shape _'),
          ('int', 'int _,'),
          ('Object', 'final Object _'),
        ],
      );
    });
  });

  group('wildcard_type_matches_everything is silent for', () {
    test('a type that tests something: Object on a value that may be null, '
        'a subtype, and Object or int on a dynamic value', () async {
      await expectReported('''
int describe(Object? any, Object value, dynamic loose) {
  final a = switch (any) {
    Object _ => 1,
    _ => 2,
  };
  final b = switch (value) {
    int _ => 3,
    _ => 4,
  };
  final c = switch (loose) {
    Object _ => 5,
    int _ => 6,
    _ => 7,
  };
  return a + b + c;
}
''', []);
    });

    test('a wildcard without a type, a typed variable, and the wildcards of '
        'a declaration, whose types are the context of the value', () async {
      await expectReported('''
int describe((int, double) pair, Object value) {
  final (int _, b) = pair;
  final (num _, double c) = (1, 2.0);
  final kind = switch (value) {
    final Object bound => bound.hashCode,
  };
  return switch (pair) {
    (_, _) => kind + b.round() + c.round(),
  };
}
''', []);
    });
  });

  group("the fix of wildcard_type_matches_everything in assay's engine", () {
    test(
      'deletes the type with the space after it, keeping a keyword',
      () async {
        expect(
          await fixedSource(rule, '''
int describe(Object value, List<int> sizes) {
  if (value case final Object _) return 1;
  return switch (sizes) {
    [int _, ...] => 2,
    _ => 3,
  };
}
'''),
          '''
int describe(Object value, List<int> sizes) {
  if (value case final _) return 1;
  return switch (sizes) {
    [_, ...] => 2,
    _ => 3,
  };
}
''',
        );
      },
    );

    test('is not offered where a comment stands in the type or before the '
        'name', () async {
      const source = '''
int describe(Object value) => switch (value) {
  Object /* any */ _ => 1,
};
''';
      expect(await violationsOf(rule, source), hasLength(1));
      expect(await fixedSource(rule, source), source);
    });
  });
}
