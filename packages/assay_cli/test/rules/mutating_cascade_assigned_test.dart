import 'package:assay/assay.dart';
import 'package:test/test.dart';

import '../support/rule_harness.dart';
import '../support/text_places.dart';

void main() {
  const rule = MutatingCascadeAssigned();

  /// Asserts that the rule reports [source] exactly at [texts], each the
  /// first appearance of its text.
  Future<void> expectReported(String source, List<String> texts) async {
    expect(await violationsOf(rule, source), [
      for (final text in texts)
        isViolationOf(rule.name, rangeOfText(source, text)),
    ]);
  }

  group('mutating_cascade_assigned declares', () {
    test('that it is an advisory Dart rule whose lowest preset is '
        'recommended, with a fix and without rule parameters of its own', () {
      expect(rule.name, 'mutating_cascade_assigned');
      expect(rule.tier, Tier.advisory);
      expect(rule.scope, RuleScope.dart);
      expect(rule.lowestPreset, Preset.recommended);
      expect(rule.fix.description, 'Copy the collection before changing it');
      expect(rule.parameterSchema.own, isEmpty);
    });

    test('a message and a how-to-fix text of one line each, and the address '
        'of its documentation page', () {
      expect(rule.message, isNot(contains('\n')));
      expect(rule.howToFix, isNot(contains('\n')));
      expect(rule.documentationAddress.pathSegments.last, rule.name);
    });
  });

  group('mutating_cascade_assigned reports', () {
    test('a sorted list that initializes a variable, at the cascade, with '
        'the message and the how-to-fix text of the rule', () async {
      const source = '''
List<int> ranked(List<int> scores) {
  final sorted = scores..sort();
  return sorted.reversed.toList();
}
''';
      final violations = await violationsOf(rule, source);

      expect(violations, [
        isViolationOf(rule.name, rangeOfText(source, 'scores..sort()')),
      ]);
      expect(violations.single.message, rule.message);
      expect(violations.single.howToFix, rule.howToFix);
    });

    test('a getter with an arrow body, a return, an assignment to another '
        'variable and an argument, on a field, a property and a !', () async {
      await expectReported(
        '''
class Board {
  Board(this._names, this.counts);

  final List<String> _names;
  final Map<String, int> counts;
  Set<int>? marks;
  late Map<String, int> lastCounts;

  List<String> get sorted => _names..sort();

  Map<String, int> withTotal() {
    return counts..['total'] = 0;
  }

  void keep(Board other) {
    lastCounts = other.counts..remove('total');
    print(marks!..add(1));
    show(names: this._names..shuffle());
  }

  void show({required List<String> names}) {}
}
''',
        [
          '_names..sort()',
          "counts..['total'] = 0",
          "other.counts..remove('total')",
          'marks!..add(1)',
          'this._names..shuffle()',
        ],
      );
    });

    test('a local variable that holds a collection the code already holds, '
        'or that is assigned again', () async {
      await expectReported(
        '''
List<int> pick(Map<String, List<int>> groups, List<int> fallback) {
  final group = groups['a'] ?? fallback;
  var chosen = <int>[];
  chosen = fallback;
  print(chosen..add(1));
  return group..sort();
}
''',
        ['chosen..add(1)', 'group..sort()'],
      );
    });

    test(
      'a function literal whose arrow body gives the changed list',
      () async {
        await expectReported(
          '''
List<int> Function() sorter(List<int> items) => () => items..sort();
''',
          ['items..sort()'],
        );
      },
    );

    test('a cascade on a parameter of a function it is not the result of, or '
        'of a function that is no literal', () async {
      const source = '''
List<int> sortedCopy(List<int> items) => items..sort();

void run(List<List<int>> rows) {
  rows.forEach((row) {
    final sorted = row..sort();
    print(sorted);
  });
}
''';
      expect(await violationsOf(rule, source), [
        isViolationOf(rule.name, rangeOfText(source, 'items..sort()')),
        isViolationOf(rule.name, rangeOfText(source, 'row..sort()')),
      ]);
    });
  });

  group('mutating_cascade_assigned does not report', () {
    test('a cascade that is a statement, or the arrow body of a function '
        'that returns nothing', () async {
      await expectReported('''
void run(List<int> items, void Function(void Function()) later) {
  items..sort()..add(1);
  later(() => items..sort());
}

void sortAll(List<int> items) => items..sort();
''', []);
    });

    test('a cascade on a fresh collection: a literal, a constructor call or '
        'a method call', () async {
      await expectReported('''
List<List<int>> copies(List<int> items) {
  final spread = [...items]..sort();
  final listed = items.toList()..sort();
  final made = List.of(items)..sort();
  return [spread, listed, made];
}
''', []);
    });

    test('a local variable that a literal, a constructor call or a call, '
        'also awaited, initializes and nothing assigns again: a collection '
        'the function fills itself', () async {
      await expectReported('''
List<String> namesOf(Map<String, int> counts) {
  final names = <String>[];
  for (final name in counts.keys) {
    names.add(name);
  }
  return names..sort();
}

Future<List<int>> loaded(Future<List<int>> Function() load) async {
  final values = await load();
  return values..sort();
}

List<int> copied(List<int> items) {
  final copy = List.of(items);
  final again = [...items]..shuffle();
  print(again..add(1));
  return copy..sort();
}
''', []);
    });

    test('a cascade that only reads, or assigns back to its own '
        'variable', () async {
      await expectReported('''
List<int> run(List<int> items) {
  final length = (items..first).length;
  items = items..sort();
  print(length);
  return items..toString();
}
''', []);
    });

    test('a section that changes something it reads from the target, and '
        'not the target', () async {
      await expectReported('''
class Board {
  final List<List<int>> _rows = [
    [0],
    [1],
  ];
  final Map<String, List<int>> _byKey = {'a': []};

  List<List<int>> marked() => _rows..[0].add(9);

  List<List<int>> firstSorted() => _rows..first.sort();

  Map<String, List<int>> tagged() => _byKey..['a']!.add(1);

  List<List<int>> cleared() => _rows..[0][0] = 0;
}
''', []);
    });

    test('a cascade on a parameter of the function literal whose result it '
        'is, as given to fold or to update of a map', () async {
      await expectReported('''
List<int> flatten(List<List<int>> rows) =>
    rows.fold<List<int>>([], (all, row) => all..addAll(row));

Set<int> collect(List<int> ids) => ids.fold(<int>{}, (seen, id) {
  return seen..add(id);
});

void group(Map<String, List<int>> groups, String key, int value) {
  groups.update(key, (list) => (list..add(value)), ifAbsent: () => [value]);
}
''', []);
    });
  });

  group("the fix of mutating_cascade_assigned in assay's engine", () {
    test('copies a list, a set and a map into a literal of their kind before '
        'the cascade', () async {
      expect(
        await fixedSource(rule, '''
List<int> sortedOf(List<int> items) => items..sort();

Set<int> withOne(Set<int> seen) => seen..add(1);

Map<String, int> withTotal(Map<String, int> counts) =>
    counts..['total'] = 0;
'''),
        '''
List<int> sortedOf(List<int> items) => [...items]..sort();

Set<int> withOne(Set<int> seen) => {...seen}..add(1);

Map<String, int> withTotal(Map<String, int> counts) =>
    {...counts}..['total'] = 0;
''',
      );
    });

    test('is not offered for a null-aware cascade, or a collection of '
        'another type', () async {
      const source = '''
import 'dart:collection';

List<int>? sortedOf(List<int>? items) => items?..sort();

UnmodifiableListView<int> viewOf(UnmodifiableListView<int> view) =>
    view..sort();
''';
      expect(await violationsOf(rule, source), hasLength(2));
      expect(await fixedSource(rule, source), source);
    });
  });

  group("mutating_cascade_assigned, in assay's engine,", () {
    test('is silenced by a suppression that names it by its name alone, '
        'with its justification', () async {
      const source = '''
List<int> run(List<int> items) {
  // The caller wants its own list sorted as well.
  // ignore: mutating_cascade_assigned
  final sorted = items..sort();
  final again = items..sort();
  return [...sorted, ...again];
}
''';
      expect(await violationsOf(rule, source), [
        isViolationOf(
          rule.name,
          rangeOfText(source, 'items..sort()', occurrence: 1),
        ),
      ]);
    });
  });
}
