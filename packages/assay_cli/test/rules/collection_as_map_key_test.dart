import 'package:assay/assay.dart';
import 'package:test/test.dart';

import '../support/rule_harness.dart';
import '../support/text_places.dart';

void main() {
  const rule = CollectionAsMapKey();

  /// Asserts that the rule reports [source] exactly at [places].
  Future<void> expectReported(
    String source,
    List<ViolationRange> places,
  ) async {
    expect(await violationsOf(rule, source), [
      for (final place in places) isViolationOf(rule.name, place),
    ]);
  }

  group('collection_as_map_key declares', () {
    test('that it is a blocking Dart rule whose lowest preset is '
        'recommended, without a fix and without rule parameters of its '
        'own', () {
      expect(rule.name, 'collection_as_map_key');
      expect(rule.tier, Tier.blocking);
      expect(rule.scope, RuleScope.dart);
      expect(rule.lowestPreset, Preset.recommended);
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

  group('collection_as_map_key reports', () {
    test('the key type of a map written as a list, at the key type, once, '
        'with the message and the how-to-fix text of the rule', () async {
      const source = '''
final Map<List<int>, String> labels = {};

String? labelOf(int a, int b) => labels[[a, b]];
''';
      final violations = await violationsOf(rule, source);

      expect(violations, [
        isViolationOf(rule.name, rangeOfText(source, 'List<int>')),
      ]);
      expect(violations.single.message, rule.message);
      expect(violations.single.howToFix, rule.howToFix);
    });

    test('the element type of a set, the key types of HashMap, '
        'LinkedHashMap, HashSet and LinkedHashSet, a parameter, a return '
        'type and a type alias', () async {
      const source = '''
import 'dart:collection';

typedef Seen = Set<Set<String>>;

final HashMap<Map<String, int>, int> counts = HashMap();
final LinkedHashMap<Iterable<int>, int> sums = LinkedHashMap();
final HashSet<List<String>> paths = HashSet();
final LinkedHashSet<List<String>> routes = LinkedHashSet();

Map<List<int>, int> invert(Set<List<int>> rows) => {};
''';
      await expectReported(source, [
        rangeOfText(source, 'Set<String>'),
        rangeOfText(source, 'Map<String, int>'),
        rangeOfText(source, 'Iterable<int>'),
        rangeOfText(source, 'List<String>'),
        rangeOfText(source, 'List<String>', occurrence: 1),
        rangeOfText(source, 'List<int>'),
        rangeOfText(source, 'List<int>', occurrence: 1),
      ]);
    });

    test('the type arguments of a literal and of a constructor call, and a '
        'literal without them whose keys or elements are lists', () async {
      const source = '''
void run() {
  final labels = <List<int>, String>{};
  final seen = <Set<int>>{};
  final copy = Map<List<int>, String>.of(labels);
  final grid = {[1, 2]: 'a', [3, 4]: 'b'};
  final rows = {[1], [2]};
  print([labels, seen, copy, grid, rows]);
}
''';
      await expectReported(source, [
        rangeOfText(source, 'List<int>'),
        rangeOfText(source, 'Set<int>'),
        rangeOfText(source, 'List<int>', occurrence: 1),
        rangeOfText(source, "{[1, 2]: 'a', [3, 4]: 'b'}"),
        rangeOfText(source, '{[1], [2]}'),
      ]);
    });
  });

  group('collection_as_map_key does not report', () {
    test('a key of a record, a string, Object or dynamic, a type parameter, '
        'or a collection as a value', () async {
      await expectReported('''
class Cache<K, V> {
  final Map<K, V> _entries = {};
  final Map<(int, int), String> cells = {(1, 2): 'a'};
  final Map<String, List<int>> lists = {'a': [1]};
  final Set<Object> anything = {};
  final Map<dynamic, int> loose = {};

  V? read(K key) => _entries[key];
}
''', []);
    });

    test('a map or a set that compares by identity on purpose, by a '
        'function it is given, or by an order, and the type written for a '
        'variable it initializes', () async {
      await expectReported('''
import 'dart:collection';

bool sameList(List<int> a, List<int> b) => a.length == b.length;

final Map<List<int>, String> byIdentity = Map.identity();
final Set<List<int>> seen = Set.identity();
final byFunction = LinkedHashMap<List<int>, String>(
  equals: sameList,
  hashCode: Object.hashAll,
);
final sorted = SplayTreeMap<List<int>, String>(
  (a, b) => a.length - b.length,
);
final Map<List<int>, int> identityHashed = HashMap.identity();
''', []);
    });

    test('a literal that holds nothing, or one whose type is written for '
        'the variable it initializes or the function that returns it, '
        'where that type is reported', () async {
      const source = '''
Map<List<int>, String> empty() {
  final Map<List<int>, String> grid = {[1]: 'a'};
  return {...grid};
}

Set<List<int>> rows() => {[1]};

void reset(Map<List<int>, String> grid) {
  grid.addAll({});
}
''';
      await expectReported(source, [
        rangeOfText(source, 'List<int>'),
        rangeOfText(source, 'List<int>', occurrence: 1),
        rangeOfText(source, 'List<int>', occurrence: 2),
        rangeOfText(source, 'List<int>', occurrence: 3),
      ]);
    });

    test('a key type of a package that may compare its contents', () async {
      await expectReported('''
class Path {
  const Path(this.steps);

  final List<String> steps;

  @override
  bool operator ==(Object other) => other is Path && other.steps == steps;

  @override
  int get hashCode => steps.length;
}

final Map<Path, int> visits = {};
''', []);
    });
  });

  group("collection_as_map_key, in assay's engine,", () {
    test('is silenced by a suppression that names it by its name alone, '
        'with its justification', () async {
      const source = '''
// Each list is kept as one object and looked up by itself.
// ignore: collection_as_map_key
final Map<List<int>, String> kept = {};
final Map<List<int>, String> other = {};
''';
      await expectReported(source, [
        rangeOfText(source, 'List<int>', occurrence: 1),
      ]);
    });
  });
}
