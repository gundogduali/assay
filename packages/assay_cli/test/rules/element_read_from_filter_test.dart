import 'package:assay/assay.dart';
import 'package:test/test.dart';

import '../support/rule_harness.dart';
import '../support/text_places.dart';

void main() {
  const rule = ElementReadFromFilter();

  /// Asserts that the rule reports [source] exactly at [places], each a
  /// text with the text around it that tells it apart.
  Future<void> expectReported(
    String source,
    List<(String, String)> places, {
    Placed placed = const Placed(),
  }) async {
    expect(await violationsOf(rule, source, placed: placed), [
      for (final (text, inside) in places)
        isViolationOf(rule.name, rangeOfText(source, text, inside: inside)),
    ]);
  }

  group('element_read_from_filter declares', () {
    test('that it is an advisory Dart rule whose lowest preset is strict, '
        'without a fix and without rule parameters of its own', () {
      expect(rule.name, 'element_read_from_filter');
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

  group('element_read_from_filter reports', () {
    test('first of what where kept, at the name of the member, with the '
        'message and the how-to-fix text of the rule', () async {
      const source = '''
int big(List<int> values) => values.where((value) => value > 2).first;
''';
      final violations = await violationsOf(rule, source);

      expect(violations, [
        isViolationOf(rule.name, rangeOfText(source, 'first')),
      ]);
      expect(violations.single.message, rule.message);
      expect(violations.single.howToFix, rule.howToFix);
    });

    test('last, single and reduce, the other filters, what map and toList '
        'make of a filter, a local that holds one, and a filter of a tested '
        'collection', () async {
      await expectReported(
        r'''
int all(List<int> values, List<Object?> things) {
  final a = values.where((v) => v > 2).last;
  final b = values.where((v) => v > 2).single;
  final c = values.where((v) => v > 2).reduce((x, y) => x + y);
  final d = things.whereType<int>().first;
  final e = values.skipWhile((v) => v < 2).first;
  final f = values.takeWhile((v) => v < 2).first;
  final g = things.nonNulls.first;
  final h = values.where((v) => v > 2).map((v) => v * 2).toList().first;
  final small = values.where((v) => v < 2);
  final i = small.first;
  if (values.isNotEmpty) print(values.where((v) => v > 2).first);
  return a + b + c + d + e + f + h + i + '$g'.length;
}
''',
        [
          ('last', 'v > 2).last'),
          ('single', 'v > 2).single'),
          ('reduce', 'v > 2).reduce'),
          ('first', 'whereType<int>().first'),
          ('first', 'v < 2).first;\n  final f'),
          ('first', 'takeWhile((v) => v < 2).first'),
          ('first', 'nonNulls.first'),
          ('first', 'toList().first'),
          ('first', 'small.first'),
          ('first', 'print(values.where((v) => v > 2).first'),
        ],
      );
    });
  });

  group('element_read_from_filter is silent for', () {
    test('a collection that no filter made, and a read that cannot '
        'throw', () async {
      await expectReported('''
int plain(List<int> values, Map<String, int> map) =>
    values.first + map.values.last + values.skip(1).first +
    (values.where((v) => v > 2).firstOrNull ?? 0);
''', []);
    });

    test('a filter tested around the read: by if, a when clause, a '
        'conditional, &&, ||, while, an early return, an assert and a loop '
        'over it', () async {
      await expectReported(r'''
int guarded(List<int> values, List<Object?> things) {
  var sum = 0;
  final big = values.where((v) => v > 2);
  if (big.isNotEmpty) sum += big.first;
  if (things case [_, ...] when things.nonNulls.isNotEmpty) {
    sum += things.nonNulls.length;
    sum += '${things.nonNulls.first}'.length;
  }
  sum += big.isEmpty ? 0 : big.last;
  sum += big.length == 1 && big.single > 0 ? 1 : 0;
  sum += big.isEmpty || big.first > 0 ? 1 : 0;
  final queue = big.toList();
  while (queue.isNotEmpty) {
    sum += queue.removeLast() + queue.reversed.first;
  }
  for (final value in big) {
    sum += value + big.first;
  }
  return sum;
}

int early(List<int> values) {
  final big = values.where((v) => v > 2);
  if (big.isEmpty) return 0;
  return big.first;
}

int asserted(List<int> values) {
  final big = values.where((v) => v > 2).toList();
  assert(big.isNotEmpty);
  return big.reduce((a, b) => a + b);
}

int added(List<int> values) {
  final big = values.where((v) => v > 2).toList();
  big.add(0);
  return big.last;
}
''', []);
    });

    test('a null-aware read, a filter of the project, a local assigned '
        'again, and a file on the test side', () async {
      await expectReported('''
class Bag {
  Iterable<int> where(bool Function(int) test) => [1];
}

int other(List<int>? maybe, Bag bag, List<int> values) {
  var some = values.where((v) => v > 2);
  some = [1];
  return (maybe?.where((v) => v > 2)?.first ?? 0) +
      bag.where((v) => v > 0).first +
      some.first;
}
''', []);
      await expectReported(
        '''
int big(List<int> values) => values.where((value) => value > 2).first;
''',
        [],
        placed: const Placed(path: 'test/big_test.dart'),
      );
    });
  });
}
