import 'package:assay/assay.dart';
import 'package:test/test.dart';

import '../support/rule_harness.dart';
import '../support/text_places.dart';

void main() {
  const rule = GetterHidesSuperField();

  /// Asserts that the rule reports [source] exactly at the name of each
  /// getter of [getters], each the first appearance of `get` and its name.
  Future<void> expectReported(String source, List<String> getters) async {
    expect(await violationsOf(rule, source), [
      for (final getter in getters)
        isViolationOf(
          rule.name,
          rangeOfText(source, getter.split(' ').first, inside: 'get $getter'),
        ),
    ]);
  }

  group('getter_hides_super_field declares', () {
    test('that it is an advisory Dart rule whose lowest preset is strict, '
        'without a fix and without rule parameters of its own', () {
      expect(rule.name, 'getter_hides_super_field');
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

  group('getter_hides_super_field reports', () {
    test('a getter over a field that a super parameter passes a value to, at '
        'the name of the getter, with the message and the how-to-fix text of '
        'the rule', () async {
      const source = '''
class Base {
  Base(this.value);

  final int value;
}

class Child extends Base {
  Child(super.value);

  @override
  int get value => 0;
}
''';
      final violations = await violationsOf(rule, source);

      expect(violations, [
        isViolationOf(
          rule.name,
          rangeOfText(source, 'value', inside: 'int get value'),
        ),
      ]);
      expect(violations.single.message, rule.message);
      expect(violations.single.howToFix, rule.howToFix);
    });

    test('a value passed as an argument of the super constructor, a named '
        'one, and one passed through a chain of super parameters', () async {
      await expectReported(
        '''
class Base {
  Base(this.width, {required this.height});

  final int width;
  final int height;
}

class Middle extends Base {
  Middle(super.width, {required super.height});
}

class Fixed extends Base {
  Fixed(int width, int height) : super(width, height: height);

  @override
  int get width => 5;

  @override
  int get height => 2;
}

class Deep extends Middle {
  Deep(super.width, {required super.height});

  @override
  int get height => 3;
}
''',
        ['width => 5', 'height => 2', 'height => 3'],
      );
    });
  });

  group('getter_hides_super_field is silent for', () {
    test('a getter that reads the field through super, and one of a class '
        'that reads it through super elsewhere', () async {
      await expectReported('''
class Base {
  Base(this.value, this.size);

  final int value;
  final int size;
}

class Doubled extends Base {
  Doubled(super.value, super.size);

  @override
  int get value => super.value * 2;

  @override
  int get size => 0;

  int stored() => super.size;
}
''', []);
    });

    test('a field no constructor of the class passes a value to, a getter '
        'over a getter, and an abstract getter', () async {
      await expectReported('''
class Base {
  Base(this.value, {this.extra = 0});

  final int value;
  final int extra;
  int get computed => value + 1;
}

class Plain extends Base {
  Plain() : super(1);

  @override
  int get extra => 2;
}

class Mapped extends Base {
  Mapped(super.value);

  @override
  int get computed => 3;
}

abstract class Shape extends Base {
  Shape(super.value);

  @override
  int get value;
}
''', []);
    });

    test('a constant the class passes to fill a parameter: a literal, a '
        'negative one, a const creation and the name of a constant', () async {
      await expectReported('''
const none = 0;

class Base {
  const Base(this.a, this.b, this.c, this.d);

  final int a;
  final int b;
  final Object c;
  final int d;
}

class Filled extends Base {
  const Filled() : super(1, -1, const Object(), none);

  @override
  int get a => 2;
  @override
  int get b => 3;
  @override
  Object get c => 4;
  @override
  int get d => 5;
}
''', []);
    });

    test('a value passed to a parameter of the super constructor that is no '
        'field formal parameter', () async {
      await expectReported('''
class Base {
  Base(int seed) : value = seed + 1;

  final int value;
}

class Child extends Base {
  Child(super.seed);

  @override
  int get value => 0;
}
''', []);
    });
  });
}
