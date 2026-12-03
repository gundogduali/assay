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
    test('that it is an advisory Dart rule whose lowest preset is '
        'recommended, without a fix and without rule parameters of its '
        'own', () {
      expect(rule.name, 'collection_as_map_key');
      expect(rule.tier, Tier.advisory);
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

    test('the key types of HashMap and LinkedHashMap, a parameter, a return '
        'type and a type alias', () async {
      const source = '''
import 'dart:collection';

typedef Grid = Map<Set<String>, int>;

final HashMap<Map<String, int>, int> counts = HashMap();
final LinkedHashMap<Iterable<int>, int> sums = LinkedHashMap();

Map<List<int>, int> invert(Map<List<String>, int> rows) => {};
''';
      await expectReported(source, [
        rangeOfText(source, 'Set<String>'),
        rangeOfText(source, 'Map<String, int>'),
        rangeOfText(source, 'Iterable<int>'),
        rangeOfText(source, 'List<int>'),
        rangeOfText(source, 'List<String>'),
      ]);
    });

    test('the type arguments of a map literal and of a constructor call, '
        'and the first key of a map literal without them whose keys are '
        'lists', () async {
      const source = '''
void run() {
  final labels = <List<int>, String>{};
  final copy = Map<List<int>, String>.of(labels);
  final grid = {[1, 2]: 'a', [3, 4]: 'b'};
  print([labels, copy, grid]);
}
''';
      await expectReported(source, [
        rangeOfText(source, 'List<int>'),
        rangeOfText(source, 'List<int>', occurrence: 1),
        rangeOfText(source, '[1, 2]'),
      ]);
    });

    test('the type of a variable or a field that only map literals and maps '
        'of the SDK made by their == are given', () async {
      const source = '''
import 'dart:collection';

class Board {
  Board() : _marks = HashMap();

  final Map<List<int>, String> _marks;
  Map<List<int>, int> counts = {};

  void reset() {
    counts = Map.of(counts);
    _marks.clear();
  }
}
''';
      await expectReported(source, [
        rangeOfText(source, 'List<int>'),
        rangeOfText(source, 'List<int>', occurrence: 1),
      ]);
    });

    test('a field typed with a list for its keys once, at its type, and not '
        'again at a literal assigned to it', () async {
      const source = '''
class Tiles {
  Map<List<int>, int> placed = {};

  void reset() {
    placed = {[0, 0]: 1};
  }
}
''';
      await expectReported(source, [rangeOfText(source, 'List<int>')]);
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
  final Map<Object, int> anything = {};
  final Map<dynamic, int> loose = {};

  V? read(K key) => _entries[key];
}
''', []);
    });

    test('a set of collections, whatever its type and however it is '
        'made', () async {
      await expectReported('''
import 'dart:collection';

typedef Groups = Set<Set<String>>;

final HashSet<List<String>> paths = HashSet();
final LinkedHashSet<List<String>> routes = LinkedHashSet();

Set<List<int>> rows(Set<Set<int>> blocks) => {[1], [2]};

final seen = <Set<int>>{};
final nested = {{1, 2}, {3}};
''', []);
    });

    test('a map that compares by identity on purpose, by a function it is '
        'given, or by an order, and the type written for a variable it '
        'initializes', () async {
      await expectReported('''
import 'dart:collection';

bool sameList(List<int> a, List<int> b) => a.length == b.length;

final Map<List<int>, String> byIdentity = Map.identity();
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

    test('a variable, a field or a parameter given a map of its own kind, a '
        'value of a parameter of a constructor or the result of a call, '
        'also in the initializers of a constructor and in an '
        'assignment', () async {
      await expectReported('''
import 'dart:collection';

abstract class ContentMap<K, V> implements Map<K, V> {}

ContentMap<K, V> contentMap<K, V>() => throw UnimplementedError();

final Map<List<int>, String> made = contentMap();

class Index {
  Index(this._given) : _own = Map.identity();

  final Map<List<int>, String> _given;
  final Map<List<int>, String> _own;
  late Map<List<int>, int> _later;

  void start() {
    _later = contentMap();
    print([_given, _own, _later]);
  }
}

void lookUp([Map<List<int>, int> found = const NoEntries()]) {}

class NoEntries implements Map<List<int>, int> {
  const NoEntries();

  @override
  Object? noSuchMethod(Invocation invocation) => null;
}
''', []);
    });

    test('a map type written to test or cast a value, one that a class '
        'implements or a mixin is on, and the type an extension is '
        'on', () async {
      await expectReported('''
bool isGrid(Object value) => value is Map<List<int>, int>;

bool isNoGrid(Object value) => value is! Map<List<int>, int>;

Map<Object, int> asGrid(Object value) => value as Map<List<int>, int>;

abstract class Grid implements Map<List<int>, int> {}

mixin Marks on Map<List<int>, int> {}

extension GridSize on Map<List<int>, int> {
  int get cells => length;
}
''', []);
    });

    test('a map literal passed as an argument, with type arguments or '
        'without them', () async {
      await expectReported('''
Map<K, V> copied<K, V>(Map<K, V> source) => source;

final grid = copied({[1, 2]: 'a'});
final rows = copied(<List<int>, String>{[3]: 'b'});
final named = copiedFrom(source: {[4]: 'c'});

Map<K, V> copiedFrom<K, V>({required Map<K, V> source}) => source;
''', []);
    });

    test('anything on the test side of a project', () async {
      expect(
        await violationsOf(rule, '''
final Map<List<int>, String> labels = {[1, 2]: 'a'};

final grid = {[1, 2]: 'a'};
''', placed: const Placed(path: 'test/labels_test.dart')),
        isEmpty,
      );
    });

    test('a literal that holds nothing, or one whose type is written for '
        'the variable it initializes or the function that returns it, '
        'where that type is reported', () async {
      const source = '''
Map<List<int>, String> empty() {
  final Map<List<int>, String> grid = {[1]: 'a'};
  return {...grid};
}

Map<List<int>, int> rows() => {[1]: 1};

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
