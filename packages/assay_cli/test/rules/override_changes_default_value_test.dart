import 'package:assay/assay.dart';
import 'package:test/test.dart';

import '../support/rule_harness.dart';
import '../support/text_places.dart';

void main() {
  const rule = OverrideChangesDefaultValue();

  /// Asserts that the rule reports [source] exactly at [texts], each the
  /// first appearance of its text, or of its text inside the first
  /// appearance of the text after it in [inside].
  Future<void> expectReported(
    String source,
    List<String> texts, {
    Map<String, String> inside = const {},
  }) async {
    expect(await violationsOf(rule, source), [
      for (final text in texts)
        isViolationOf(
          rule.name,
          rangeOfText(source, text, inside: inside[text]),
        ),
    ]);
  }

  group('override_changes_default_value declares', () {
    test(
      'that it is an advisory Dart rule whose lowest preset is '
      'recommended, without a fix and without rule parameters of its own',
      () {
        expect(rule.name, 'override_changes_default_value');
        expect(rule.tier, Tier.advisory);
        expect(rule.scope, RuleScope.dart);
        expect(rule.lowestPreset, Preset.recommended);
        expect(rule.fix, isNull);
        expect(rule.parameterSchema.own, isEmpty);
      },
    );

    test('a message and a how-to-fix text of one line each, and the address '
        'of its documentation page', () {
      expect(rule.message, isNot(contains('\n')));
      expect(rule.howToFix, isNot(contains('\n')));
      expect(rule.documentationAddress.pathSegments.last, rule.name);
    });
  });

  group('override_changes_default_value reports', () {
    test('a named parameter with another default, at the parameter, with the '
        'message and the how-to-fix text of the rule', () async {
      const source = '''
abstract class Renderer {
  String render(String text, {int width = 80});
}

class Narrow implements Renderer {
  @override
  String render(String text, {int width = 40}) => text.padLeft(width);
}
''';
      final violations = await violationsOf(rule, source);

      expect(violations, [
        isViolationOf(rule.name, rangeOfText(source, 'int width = 40')),
      ]);
      expect(violations.single.message, rule.message);
      expect(violations.single.howToFix, rule.howToFix);
    });

    test('an optional positional parameter matched by its place under '
        'another name, an override without the annotation, one of a mixin, '
        'and a nullable parameter whose default the override drops', () async {
      await expectReported(
        '''
class Base {
  void move([int steps = 1]) {}
  void wait({Duration? delay = const Duration(seconds: 1)}) {}
}

class Fast extends Base {
  void move([int count = 2]) => print(count);
}

mixin Patient on Base {
  @override
  void wait({Duration? delay}) => print(delay);
}
''',
        ['int count = 2', 'Duration? delay'],
        inside: {'Duration? delay': 'void wait({Duration? delay})'},
      );
    });

    test('every member overridden: a superclass and an interface', () async {
      const source = '''
class Left {
  void go({String side = 'left'}) {}
}

abstract class Right {
  void go({String side = 'right'});
}

class Both extends Left implements Right {
  @override
  void go({String side = 'left'}) => print(side);
}
''';
      expect(await violationsOf(rule, source), [
        isViolationOf(
          rule.name,
          rangeOfText(source, "String side = 'left'", occurrence: 1),
        ),
      ]);
    });
  });

  group('override_changes_default_value is silent for', () {
    test(
      'the same value written another way, and a value of a constant',
      () async {
        await expectReported('''
const limit = 60;

class Base {
  void wait({Duration delay = const Duration(seconds: 60)}) {}
  void count({int max = 60}) {}
}

class Same extends Base {
  @override
  void wait({Duration delay = const Duration(minutes: 1)}) => print(delay);
  @override
  void count({int max = limit}) => print(max);
}
''', []);
      },
    );

    test('a base that gives no default, an explicit null in both, and a '
        'required or a positional parameter', () async {
      await expectReported('''
class Base {
  void a({int? value}) {}
  void b({int? value = null}) {}
  void c(int value) {}
  void d({required int value}) {}
}

class Child extends Base {
  @override
  void a({int? value = 3}) => print(value);
  @override
  void b({int? value}) => print(value);
  @override
  void c(int value) => print(value);
  @override
  void d({required int value}) => print(value);
}
''', []);
    });

    test('a parameter that the body of the override never reads', () async {
      await expectReported(r'''
class Base {
  String describe({int depth = 1}) => '$depth';
}

class Flat extends Base {
  @override
  String describe({int? depth}) => 'flat';
}
''', []);
    });

    test('a method that overrides nothing and a static method', () async {
      await expectReported('''
class Base {
  static void make({int size = 1}) {}
}

class Child extends Base {
  static void make({int size = 2}) => print(size);
  void draw({int size = 3}) => print(size);
}
''', []);
    });
  });
}
