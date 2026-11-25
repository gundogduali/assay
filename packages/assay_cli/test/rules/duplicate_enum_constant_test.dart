import 'package:assay/assay.dart';
import 'package:test/test.dart';

import '../support/rule_harness.dart';
import '../support/text_places.dart';

void main() {
  const rule = DuplicateEnumConstant();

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

  group('duplicate_enum_constant declares', () {
    test('that it is an advisory Dart rule whose lowest preset is strict, '
        'without a fix and without rule parameters of its own', () {
      expect(rule.name, 'duplicate_enum_constant');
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

  group('duplicate_enum_constant reports', () {
    test('the one constant made with the arguments of an earlier one, at its '
        'name, with a message that names the earlier one', () async {
      const source = '''
enum Endpoint {
  users('/users'),
  posts('/users'),
  tags('/tags');

  const Endpoint(this.path);

  final String path;
}
''';
      final violations = await violationsOf(rule, source);

      expect(violations, [
        isViolationOf(rule.name, rangeOfText(source, 'posts')),
      ]);
      expect(
        violations.single.message,
        "This enum constant is made with the same arguments as 'users', so "
        'the two differ only in name and index.',
      );
      expect(
        violations.single.howToFix,
        'Give the constant the arguments it was meant to have, or drop it '
        "and use 'users'.",
      );
    });

    test('named arguments in another order, a named constructor and type '
        'arguments', () async {
      await expectReported(
        '''
enum Field<T> {
  name<String>.text(label: 'Name', key: 'name'),
  title<String>.text(key: 'name', label: 'Name'),
  age<int>.text(label: 'Age', key: 'age');

  const Field.text({required this.label, required this.key});

  final String label;
  final String key;
}
''',
        [('title', 'title<')],
      );
    });
  });

  group('duplicate_enum_constant is silent for', () {
    test('constants without arguments, an enum of two constants, and '
        'constants that differ in an argument, a constructor or type '
        'arguments', () async {
      await expectReported('''
enum Plain { a, b, c }

enum Two {
  a(1),
  b(1);

  const Two(this.value);

  final int value;
}

enum Mixed<T> {
  a<int>(1),
  b<num>(1),
  c<int>.other(1),
  d<int>(2);

  const Mixed(this.value);

  const Mixed.other(this.value);

  final Object value;
}
''', []);
    });

    test('arguments that repeat more than once, as values shared by design, '
        'and values equal but written differently', () async {
      await expectReported('''
enum Indent {
  none(0),
  block(2),
  cascade(2),
  expression(4),
  infix(4);

  const Indent(this.spaces);

  final int spaces;
}

enum Gap {
  small(8),
  medium(4 + 4),
  large(16);

  const Gap(this.size);

  final int size;
}
''', []);
    });
  });
}
