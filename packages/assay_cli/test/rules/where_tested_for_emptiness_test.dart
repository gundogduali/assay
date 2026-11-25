import 'package:assay/assay.dart';
import 'package:test/test.dart';

import '../support/rule_harness.dart';
import '../support/text_places.dart';

void main() {
  const rule = WhereTestedForEmptiness();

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

  group('where_tested_for_emptiness declares', () {
    test('that it is an advisory Dart rule whose lowest preset is '
        'recommended, with a fix and without rule parameters of its own', () {
      expect(rule.name, 'where_tested_for_emptiness');
      expect(rule.tier, Tier.advisory);
      expect(rule.scope, RuleScope.dart);
      expect(rule.lowestPreset, Preset.recommended);
      expect(rule.fix.description, "Call 'any' or 'every'");
      expect(rule.parameterSchema.own, isEmpty);
    });

    test('a message and a how-to-fix text of one line each, and the address '
        'of its documentation page', () {
      expect(rule.message, isNot(contains('\n')));
      expect(rule.howToFix, isNot(contains('\n')));
      expect(rule.documentationAddress.pathSegments.last, rule.name);
    });
  });

  group('where_tested_for_emptiness reports', () {
    test('isNotEmpty of a where on a list, from the list on, with the '
        'message and the how-to-fix text of the rule', () async {
      const source = '''
bool anyLarge(List<int> sizes) => sizes.where((size) => size > 9).isNotEmpty;
''';
      final violations = await violationsOf(rule, source);

      expect(violations, [
        isViolationOf(
          rule.name,
          rangeOfText(source, 'sizes.where((size) => size > 9).isNotEmpty'),
        ),
      ]);
      expect(violations.single.message, rule.message);
      expect(violations.single.howToFix, rule.howToFix);
    });

    test('isEmpty of a where with a tear-off, on a set, an iterable and a '
        'chain of calls', () async {
      await expectReported(
        '''
bool isBlank(String text) => text.trim().isEmpty;

bool check(Set<String> names, Iterable<String> lines, List<int> sizes) {
  final noBlankName = names.where(isBlank).isEmpty;
  final someBlankLine = lines.where(isBlank).isNotEmpty;
  return noBlankName &&
      someBlankLine &&
      sizes.map((size) => size * 2).where((size) => size > 4).isEmpty;
}
''',
        [
          ('names.where(isBlank).isEmpty', 'names.where(isBlank).isEmpty'),
          (
            'lines.where(isBlank).isNotEmpty',
            'lines.where(isBlank).isNotEmpty',
          ),
          (
            'sizes.map((size) => size * 2).where((size) => size > 4).isEmpty',
            'sizes.map((size) => size * 2).where((size) => size > 4).isEmpty',
          ),
        ],
      );
    });
  });

  group('where_tested_for_emptiness is silent for', () {
    test('a where read with ?. or in a cascade, a filter in brackets, a '
        'whereType and a where kept for more than its emptiness', () async {
      await expectReported('''
bool check(List<int>? sizes, List<Object> things) {
  final large = sizes?.where((size) => size > 9).isEmpty ?? true;
  final kept = (things.where((thing) => thing is int)).isEmpty;
  final ints = things.whereType<int>().isEmpty;
  final filtered = things.where((thing) => thing is String);
  return large && kept && ints && filtered.isEmpty && filtered.length > 1;
}
''', []);
    });

    test('the where of a stream, whose isEmpty is a future, and a where of '
        'a class of the project', () async {
      await expectReported('''
class Shelf {
  Shelf where(bool Function(int) test) => this;
  bool get isEmpty => false;
}

Future<bool> check(Stream<int> sizes, Shelf shelf) async {
  final none = await sizes.where((size) => size > 9).isEmpty;
  return none || shelf.where((size) => size > 1).isEmpty;
}
''', []);
    });
  });

  group("the fix of where_tested_for_emptiness in assay's engine", () {
    test('writes any for isNotEmpty, every without the negation of an '
        'arrow, and a negated any for any other isEmpty', () async {
      expect(
        await fixedSource(rule, '''
bool isBlank(String text) => text.trim().isEmpty;

bool check(List<String> names, List<int> sizes) =>
    names.where(isBlank).isNotEmpty ||
    sizes.where((size) => !size.isEven).isEmpty ||
    names.where(isBlank).isEmpty;
'''),
        '''
bool isBlank(String text) => text.trim().isEmpty;

bool check(List<String> names, List<int> sizes) =>
    names.any(isBlank) ||
    sizes.every((size) => size.isEven) ||
    !names.any(isBlank);
''',
      );
    });

    test('puts a negated any in brackets where the place binds tighter, '
        'and is not offered where a comment stands in the test', () async {
      expect(
        await fixedSource(rule, '''
String check(List<int> sizes) => sizes.where((size) => size > 1).isEmpty.toString();
'''),
        '''
String check(List<int> sizes) => (!sizes.any((size) => size > 1)).toString();
''',
      );
      const commented = '''
bool check(List<int> sizes) => sizes.where((size) => size > 1) /* any */ .isEmpty;
''';
      expect(await violationsOf(rule, commented), hasLength(1));
      expect(await fixedSource(rule, commented), commented);
    });
  });
}
