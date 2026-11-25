import 'package:assay/assay.dart';
import 'package:test/test.dart';

import '../support/rule_harness.dart';
import '../support/text_places.dart';

void main() {
  const rule = ContainsOnMapKeys();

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

  group('contains_on_map_keys declares', () {
    test('that it is an advisory Dart rule whose lowest preset is '
        'recommended, with a fix and without rule parameters of its own', () {
      expect(rule.name, 'contains_on_map_keys');
      expect(rule.tier, Tier.advisory);
      expect(rule.scope, RuleScope.dart);
      expect(rule.lowestPreset, Preset.recommended);
      expect(rule.fix.description, "Call 'containsKey'");
      expect(rule.parameterSchema.own, isEmpty);
    });

    test('a message and a how-to-fix text of one line each, and the address '
        'of its documentation page', () {
      expect(rule.message, isNot(contains('\n')));
      expect(rule.howToFix, isNot(contains('\n')));
      expect(rule.documentationAddress.pathSegments.last, rule.name);
    });
  });

  group('contains_on_map_keys reports', () {
    test('contains on the keys of a map, at the call from the map on, with '
        'the message and the how-to-fix text of the rule', () async {
      const source = '''
bool has(Map<String, int> prices, String name) => prices.keys.contains(name);
''';
      final violations = await violationsOf(rule, source);

      expect(violations, [
        isViolationOf(
          rule.name,
          rangeOfText(source, 'prices.keys.contains(name)'),
        ),
      ]);
      expect(violations.single.message, rule.message);
      expect(violations.single.howToFix, rule.howToFix);
    });

    test('the keys of a field, of a map of dart:collection and of a class '
        'that implements Map, also read with ?. and negated', () async {
      await expectReported(
        '''
import 'dart:collection';

abstract class Registry implements Map<String, Object> {}

class Cache {
  final Map<int, String> _entries = {};
  bool holds(int key) => !this._entries.keys.contains(key);
}

bool check(SplayTreeMap<int, int> tree, Registry? registry, String name) =>
    tree.keys.contains(1) || (registry?.keys.contains(name) ?? false);
''',
        [
          (
            'this._entries.keys.contains(key)',
            'this._entries.keys.contains(key)',
          ),
          ('tree.keys.contains(1)', 'tree.keys.contains(1)'),
          ('registry?.keys.contains(name)', 'registry?.keys.contains(name)'),
        ],
      );
    });
  });

  group('contains_on_map_keys is silent for', () {
    test('contains on the values of a map, on a list or a set, and on keys '
        'of a class that is no map', () async {
      await expectReported('''
class Index {
  Iterable<String> get keys => const ['a'];
}

bool check(Map<String, int> prices, List<String> names, Index index) =>
    prices.values.contains(1) ||
    names.contains('a') ||
    prices.keys.toSet().contains('a') ||
    index.keys.contains('a');
''', []);
    });

    test(
      'a cascade, and a contains with a named argument of its own',
      () async {
        await expectReported('''
extension on Iterable<String> {
  bool containsText(String text, {bool caseless = false}) => contains(text);
}

void check(Map<String, int> prices) {
  prices.keys
    ..contains('a')
    ..length;
  prices.keys.containsText('a', caseless: true);
}
''', []);
      },
    );
  });

  group("the fix of contains_on_map_keys in assay's engine", () {
    test('calls containsKey on the map, keeping a ?. before keys', () async {
      expect(
        await fixedSource(rule, '''
bool check(Map<String, int> prices, Map<String, int>? spare) =>
    prices.keys.contains('a') && (spare?.keys.contains('b') ?? false);
'''),
        '''
bool check(Map<String, int> prices, Map<String, int>? spare) =>
    prices.containsKey('a') && (spare?.containsKey('b') ?? false);
''',
      );
    });

    test(
      'is not offered where a comment stands between keys and contains',
      () async {
        const source = '''
bool check(Map<String, int> prices) => prices.keys /* all */ .contains('a');
''';
        expect(await violationsOf(rule, source), hasLength(1));
        expect(await fixedSource(rule, source), source);
      },
    );
  });
}
