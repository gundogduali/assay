import 'package:assay/assay.dart';
import 'package:test/test.dart';

import '../support/rule_harness.dart';
import '../support/text_places.dart';

void main() {
  const rule = TypedSourceCopiedWithFrom();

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

  group('typed_source_copied_with_from declares', () {
    test('that it is an advisory Dart rule whose lowest preset is '
        'recommended, with a fix and without rule parameters of its own', () {
      expect(rule.name, 'typed_source_copied_with_from');
      expect(rule.tier, Tier.advisory);
      expect(rule.scope, RuleScope.dart);
      expect(rule.lowestPreset, Preset.recommended);
      expect(rule.fix.description, "Use 'of'");
      expect(rule.parameterSchema.own, isEmpty);
    });

    test('a message and a how-to-fix text of one line each, and the address '
        'of its documentation page', () {
      expect(rule.message, isNot(contains('\n')));
      expect(rule.howToFix, isNot(contains('\n')));
      expect(rule.documentationAddress.pathSegments.last, rule.name);
    });
  });

  group('typed_source_copied_with_from reports', () {
    test('a List.from with written type arguments of a list of that type, '
        'at the constructor name, with the message and the how-to-fix text '
        'of the rule', () async {
      const source = '''
List<int> copy(List<int> sizes) => List<int>.from(sizes);
''';
      final violations = await violationsOf(rule, source);

      expect(violations, [
        isViolationOf(rule.name, rangeOfText(source, 'List<int>.from')),
      ]);
      expect(violations.single.message, rule.message);
      expect(violations.single.howToFix, rule.howToFix);
    });

    test('a Set, a Map and collections of dart:collection, elements of a '
        'subtype, a growable argument, and type arguments that are inferred '
        'as the elements are', () async {
      await expectReported(
        '''
import 'dart:collection';

void copies(List<int> sizes, Map<String, int> prices, Set<int> ids) {
  final widened = Set<num>.from(sizes);
  final table = Map<String, int>.from(prices);
  final linked = LinkedHashSet<int>.from(ids);
  final fixed = List<int>.from(sizes, growable: false);
  final List<int> inferred = List.from(ids);
  final queue = Queue<int>.from(ids);
  print([widened, table, linked, fixed, inferred, queue]);
}
''',
        [
          ('Set<num>.from', 'Set<num>.from'),
          ('Map<String, int>.from', 'Map<String, int>.from'),
          ('LinkedHashSet<int>.from', 'LinkedHashSet<int>.from'),
          ('List<int>.from', 'List<int>.from(sizes, growable'),
          ('List.from', 'List.from(ids'),
          ('Queue<int>.from', 'Queue<int>.from'),
        ],
      );
    });
  });

  group('typed_source_copied_with_from is silent for', () {
    test('elements of a wider type, which from casts as the program runs, '
        'and a source of type dynamic or with dynamic elements', () async {
      await expectReported('''
import 'dart:convert';

void copies(List<num> numbers, List<dynamic> items, Object json) {
  final narrowed = List<int>.from(numbers);
  final fromItems = List<String>.from(items);
  final fromJson = List<String>.from(jsonDecode('[]') as dynamic);
  final untyped = List.from(items);
  print([narrowed, fromItems, fromJson, untyped]);
}
''', []);
    });

    test('type arguments that only the context gives, where of would take '
        'those of the elements instead, and inferred dynamic ones', () async {
      await expectReported('''
void copies(List<int> sizes) {
  List<num> widened = List.from(sizes);
  final loose = List.from(sizes);
  Object any = Set.from(sizes);
  print([widened, loose, any]);
}
''', []);
    });

    test('an of already, another constructor, and a from of a class of the '
        'project', () async {
      await expectReported('''
class Shelf<T> {
  Shelf.from(Iterable<T> items);
  Shelf.of(Iterable<T> items);
}

void copies(List<int> sizes) {
  print([
    List<int>.of(sizes),
    List<int>.filled(2, 0),
    Shelf<int>.from(sizes),
  ]);
}
''', []);
    });
  });

  group("the fix of typed_source_copied_with_from in assay's engine", () {
    test('writes of in place of from, keeping the type arguments and the '
        'other arguments', () async {
      expect(
        await fixedSource(rule, '''
void copies(List<int> sizes, Map<String, int> prices) {
  print([List<int>.from(sizes, growable: false), Map<String, int>.from(prices)]);
}
'''),
        '''
void copies(List<int> sizes, Map<String, int> prices) {
  print([List<int>.of(sizes, growable: false), Map<String, int>.of(prices)]);
}
''',
      );
    });
  });
}
