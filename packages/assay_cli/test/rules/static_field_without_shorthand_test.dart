import 'package:assay/assay.dart';
import 'package:test/test.dart';

import '../support/rule_harness.dart';
import '../support/text_places.dart';

/// A class with static fields of its own type, for the sources of the
/// tests.
const _size = '''
class Size {
  const Size(this.width);

  final int width;

  static const small = Size(1);
  static final large = Size(9);
  static Size get medium => const Size(5);
  static const zero = 0;
}
''';

void main() {
  const rule = StaticFieldWithoutShorthand();

  /// Asserts that the rule reports [source], after the class, exactly at
  /// [places], each a text with the text around it that tells it apart.
  Future<void> expectReported(
    String source,
    List<(String, String)> places,
  ) async {
    final text = '$_size$source';
    expect(await violationsOf(rule, text), [
      for (final (place, inside) in places)
        isViolationOf(rule.name, rangeOfText(text, place, inside: inside)),
    ]);
  }

  group('static_field_without_shorthand declares', () {
    test('that it is an advisory Dart rule whose lowest preset is strict, '
        'with a fix and without rule parameters of its own', () {
      expect(rule.name, 'static_field_without_shorthand');
      expect(rule.tier, Tier.advisory);
      expect(rule.scope, RuleScope.dart);
      expect(rule.lowestPreset, Preset.strict);
      expect(rule.fix.description, 'Use the dot shorthand');
      expect(rule.parameterSchema.own, isEmpty);
    });

    test('a message and a how-to-fix text of one line each, and the address '
        'of its documentation page', () {
      expect(rule.message, isNot(contains('\n')));
      expect(rule.howToFix, isNot(contains('\n')));
      expect(rule.documentationAddress.pathSegments.last, rule.name);
    });
  });

  group('static_field_without_shorthand reports', () {
    test('the class name before a static field passed for a parameter of '
        'the class, at the name, with the message and the how-to-fix text '
        'of the rule', () async {
      const source =
          '''
$_size
int job({required Size size}) => size.width;

int run() => job(size: Size.small);
''';
      final violations = await violationsOf(rule, source);

      expect(violations, [
        isViolationOf(
          rule.name,
          rangeOfText(source, 'Size', inside: 'Size.small);'),
        ),
      ]);
      expect(violations.single.message, rule.message);
      expect(violations.single.howToFix, rule.howToFix);
    });

    test('a positional argument, a typed variable and field, an assignment, '
        'a default value, a return, an arrow, a nullable type and a static '
        'getter', () async {
      await expectReported(
        '''
class Box {
  Box(this.size);

  Size size;
  final Size spare = Size.large;

  void reset([Size? to = Size.small]) {
    size = Size.medium;
  }
}

Size pick() {
  final Size chosen = Size.small;
  print(Box(Size.large));
  if (chosen.width > 1) return Size.medium;
  return chosen;
}

Size? none() => Size.small;
''',
        [
          ('Size', 'Size.large;'),
          ('Size', 'Size.small]'),
          ('Size', 'Size.medium;\n  }'),
          ('Size', 'Size.small;\n  print'),
          ('Size', 'Size.large));'),
          ('Size', 'Size.medium;\n  return'),
          ('Size', '=> Size.small;'),
        ],
      );
    });
  });

  group('static_field_without_shorthand is silent for', () {
    test('a place whose type is not written, another class, a field of '
        'another type, a generic parameter and an async function', () async {
      await expectReported('''
class Sizes {
  static const small = Size(1);
}

T echo<T>(T value) => value;

Future<Size> later() async => Size.small;

void places(List<Size> all) {
  final untyped = Size.small;
  final Size other = Sizes.small;
  final int zero = Size.zero;
  final Size echoed = echo(Size.small);
  all.add(Size.large);
  print([untyped, other, zero, echoed, Size.small.width]);
}
''', []);
    });

    test('the values of an enum, which are left to the writer', () async {
      await expectReported('''
enum Mode { dark, light }

int brightness({Mode mode = Mode.dark}) => mode.index;

int run() => brightness(mode: Mode.light);
''', []);
    });

    test('a library whose language version has no dot shorthands', () async {
      expect(
        await violationsOf(rule, '''
// @dart=3.9
$_size
int job({required Size size}) => size.width;

int run() => job(size: Size.small);
'''),
        isEmpty,
      );
    });
  });

  group("the fix of static_field_without_shorthand in assay's engine", () {
    test('deletes the class name and keeps the dot, also with an import '
        'prefix', () async {
      expect(
        await fixedSource(rule, '''
import 'size.dart' as sizes;

int job({required sizes.Size size}) => size.width;

int run() => job(size: sizes.Size.small) + job(size: sizes.Size.large);
''', placed: const Placed(beside: {'lib/size.dart': _size})),
        '''
import 'size.dart' as sizes;

int job({required sizes.Size size}) => size.width;

int run() => job(size: .small) + job(size: .large);
''',
      );
    });

    test('is not offered where a comment stands before the dot', () async {
      const source =
          '''
$_size
int job({required Size size}) => size.width;

int run() => job(size: Size /* the least */ .small);
''';
      expect(await violationsOf(rule, source), hasLength(1));
      expect(await fixedSource(rule, source), source);
    });
  });
}
