import 'package:assay/assay.dart';
import 'package:test/test.dart';

import '../support/rule_harness.dart';

void main() {
  const rule = DuplicateMapKey();

  /// A violation that covers [text], which starts at [line]:[column] and
  /// stays on that line.
  Matcher reportedAt(int line, int column, String text) => isViolationOf(
    'duplicate_map_key',
    ViolationRange(
      startLine: line,
      startColumn: column,
      endLine: line,
      endColumn: column + text.length,
    ),
  );

  group('duplicate_map_key declares', () {
    test('that it is a blocking Dart rule whose lowest preset is '
        'recommended, with no fix', () {
      expect(rule.name, 'duplicate_map_key');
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

  group('duplicate_map_key reports', () {
    test('a key that repeats a parameter, at the key that repeats, with the '
        'message and the how-to-fix text of the rule', () async {
      final violations = await violationsOf(rule, '''
Map<String, int> scores(String home, String away) => {
  home: 1,
  away: 2,
  home: 3,
};
''');

      expect(violations, [reportedAt(4, 3, 'home')]);
      expect(violations.single.message, rule.message);
      expect(violations.single.howToFix, rule.howToFix);
    });

    test('a chain of final fields, a local, this, and each further '
        'repetition', () async {
      final violations = await violationsOf(rule, '''
class User {
  User(this.id, this.name);
  final int id;
  final String name;

  Map<Object, String> labels() {
    final local = name;
    return {
      this.id: 'id',
      local: 'name',
      this: 'user',
      id: 'again',
      local: 'twice',
      this: 'self',
      local: 'thrice',
    };
  }
}
''');

      expect(violations, [
        reportedAt(13, 7, 'local'),
        reportedAt(14, 7, 'this'),
        reportedAt(15, 7, 'local'),
      ]);
    });
  });

  group('duplicate_map_key does not report', () {
    test('constant keys, which the analyzer reports as equal_keys_in_map '
        'in any map literal', () async {
      final violations = await violationsOf(rule, '''
enum Kind { a, b }

const first = 'first';

final plain = {'a': 1, 'a': 2, first: 3, first: 4, Kind.a: 5, Kind.a: 6};
''');

      expect(violations, isEmpty);
    });

    test('a getter written in the source, an index operator and a call, '
        'which can give another key each time', () async {
      final violations = await violationsOf(rule, '''
class Ids {
  int _next = 0;
  int get next => _next++;
}

Map<int, String> build(Ids ids, List<int> keys, int Function() key) => {
  ids.next: 'a',
  ids.next: 'b',
  keys[0]: 'c',
  keys[0]: 'd',
  key(): 'e',
  key(): 'f',
};
''');

      expect(violations, isEmpty);
    });

    test('a field that is not final, and keys that differ', () async {
      final violations = await violationsOf(rule, '''
class Counter {
  int count = 0;
  final int other = 1;

  Map<int, String> labels(int a, int b) => {
    count: 'one',
    count: 'two',
    a: 'a',
    b: 'b',
    other: 'other',
  };
}
''');

      expect(violations, isEmpty);
    });

    test('an entry under an if or a for, or that a spread brings', () async {
      final violations = await violationsOf(rule, '''
Map<String, int> build(String key, bool more, Map<String, int> rest) => {
  key: 1,
  if (more) key: 2,
  for (final _ in [1]) key: 3,
  ...{key: 4},
};
''');

      expect(violations, isEmpty);
    });
  });

  group("duplicate_map_key, in assay's engine,", () {
    test('is silenced by a suppression that names it by its name alone, '
        'with its justification', () async {
      final violations = await violationsOf(rule, '''
Map<String, int> scores(String home) => {
  home: 1,
  // The second entry replaces the first on purpose, as the format asks.
  // ignore: duplicate_map_key
  home: 2,
  home: 3,
};
''');

      expect(violations, [reportedAt(6, 3, 'home')]);
    });
  });
}
