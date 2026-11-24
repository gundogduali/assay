import 'package:assay/assay.dart';
import 'package:test/test.dart';

import '../support/rule_harness.dart';
import '../support/text_places.dart';

void main() {
  const rule = ConstantIndexInIndexedLoop();

  /// Asserts that the rule reports [source] exactly at [texts], each the
  /// first appearance of its text, in source order.
  Future<void> expectReported(String source, List<String> texts) async {
    expect(await violationsOf(rule, source), [
      for (final text in texts)
        isViolationOf(rule.name, rangeOfText(source, text)),
    ]);
  }

  group('constant_index_in_indexed_loop declares', () {
    test('that it is an advisory Dart rule whose lowest preset is strict, '
        'without a fix and without rule parameters of its own', () {
      expect(rule.name, 'constant_index_in_indexed_loop');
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

  group('constant_index_in_indexed_loop reports', () {
    test('a literal index into the list the loop counts through, at the '
        'index expression, with the message and the how-to-fix text of the '
        'rule', () async {
      const source = '''
void show(List<String> names) {
  for (var i = 0; i < names.length; i++) {
    print(names[0]);
  }
}
''';
      final violations = await violationsOf(rule, source);

      expect(violations, [
        isViolationOf(rule.name, rangeOfText(source, 'names[0]')),
      ]);
      expect(violations.single.message, rule.message);
      expect(violations.single.howToFix, rule.howToFix);
    });

    test('a bound of length less one, the bound on the left, a field and a '
        'chain of names, several indexes and a written element', () async {
      await expectReported(
        '''
final class Grid {
  Grid(this.cells, this.parent);

  final List<int> cells;
  final Grid? parent;

  void fill(List<int> row) {
    for (var i = 0; i <= cells.length - 1; i++) {
      cells[1] = cells[2] + cells.length;
    }
    for (var j = row.length; row.length > j; j++) {
      print(row[3]);
    }
    for (var k = 0; k < this.cells.length; k++) {
      print(cells[4]);
    }
  }
}
''',
        ['cells[1]', 'cells[2]', 'row[3]', 'cells[4]'],
      );
    });
  });

  group('constant_index_in_indexed_loop does not report', () {
    test("an index that is the loop's variable or reads it, a body that "
        "mentions the loop's variable, and a constant index into another "
        'collection', () async {
      await expectReported('''
void show(List<int> items, List<int> other) {
  for (var i = 0; i < items.length; i++) {
    print(items[i]);
  }
  for (var i = 0; i < items.length; i++) {
    print(items[i + 1 - 1]);
  }
  for (var i = 0; i < items.length; i++) {
    print(i + items[0]);
  }
  for (var i = 0; i < items.length; i++) {
    print(other[0]);
  }
}
''', []);
    });

    test('a body that calls a method of the collection or hands it on, a '
        'bound that is no length, and a loop of another shape', () async {
      await expectReported('''
void drain(List<int> queue, int n) {
  for (var i = 0; i < queue.length; i++) {
    print(queue[0]);
    queue.removeAt(0);
  }
  for (var i = 0; i < queue.length; i++) {
    print(queue[0]);
    print(queue);
  }
  for (var i = 0; i < n; i++) {
    print(queue[0]);
  }
  while (queue.isNotEmpty) {
    print(queue[0]);
    queue.removeAt(0);
  }
  for (final item in queue) {
    print(queue[0] + item);
  }
}
''', []);
    });
  });
}
