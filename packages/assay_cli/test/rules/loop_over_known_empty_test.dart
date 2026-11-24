import 'package:assay/assay.dart';
import 'package:test/test.dart';

import '../support/rule_harness.dart';
import '../support/text_places.dart';

void main() {
  const rule = LoopOverKnownEmpty();

  /// Asserts that the rule reports [source] exactly at [texts], each the
  /// first appearance of its text, in source order.
  Future<void> expectReported(String source, List<String> texts) async {
    expect(await violationsOf(rule, source), [
      for (final text in texts)
        isViolationOf(rule.name, rangeOfText(source, text)),
    ]);
  }

  group('loop_over_known_empty declares', () {
    test('that it is an advisory Dart rule whose lowest preset is strict, '
        'without a fix and without rule parameters of its own', () {
      expect(rule.name, 'loop_over_known_empty');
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

  group('loop_over_known_empty reports', () {
    test('a loop over a list that the if around it has found empty, at the '
        'head of the loop, with the message and the how-to-fix text of the '
        'rule', () async {
      const source = '''
void show(List<String> names) {
  if (names.isEmpty) {
    for (final name in names) {
      print(name);
    }
  }
}
''';
      final violations = await violationsOf(rule, source);

      expect(violations, [
        isViolationOf(
          rule.name,
          rangeOfText(source, 'for (final name in names)'),
        ),
      ]);
      expect(violations.single.message, rule.message);
      expect(violations.single.howToFix, rule.howToFix);
    });

    test('a length of zero, a negated isNotEmpty, an operand of &&, the '
        'else of a test that the collection has elements, a set, a final '
        'field and a loop after declarations that run no code', () async {
      await expectReported(
        r'''
final class Basket {
  Basket(this.items);

  final List<int> items;

  void show(Set<int> marks, bool loud) {
    if (items.length == 0) for (final a in items) print(a);
    if (!marks.isNotEmpty) {
      for (final b in marks) print(b);
    }
    if (loud && this.items.isEmpty) {
      const label = 'none';
      for (final c in this.items) print('$label $c');
    }
    if (marks.isNotEmpty) {
      print(marks);
    } else {
      for (final d in marks) print(d);
    }
  }
}
''',
        [
          'for (final a in items)',
          'for (final b in marks)',
          'for (final c in this.items)',
          'for (final d in marks)',
        ],
      );
    });
  });

  group('loop_over_known_empty does not report', () {
    test('a call, an assignment or another statement between the test and '
        'the loop, and a loop nested deeper in the branch', () async {
      await expectReported('''
void show(List<int> items, void Function(List<int>) fill, bool again) {
  if (items.isEmpty) {
    fill(items);
    for (final a in items) print(a);
  }
  var names = <int>[];
  if (names.isEmpty) {
    names = [1, 2];
    for (final b in names) print(b);
  }
  if (items.isEmpty) {
    items.add(1);
    for (final c in items) print(c);
  }
  if (items.isEmpty) {
    while (again) {
      for (final d in items) print(d);
      items.add(2);
    }
  }
}
''', []);
    });

    test('a field that is not final, an iterable that is no list or set, '
        'another collection, an await for, a condition that calls code, and '
        'the else of an emptiness test or the branch of an || ', () async {
      await expectReported('''
class Queue2 {
  List<int> pending = [];
  final List<int> done = [];

  Future<void> run(Iterable<int> lazy, Stream<int> events, List<int> other, bool Function() ready) async {
    if (pending.isEmpty) {
      for (final a in pending) print(a);
    }
    if (lazy.isEmpty) {
      for (final b in lazy) print(b);
    }
    if (done.isEmpty) {
      for (final c in other) print(c);
    }
    if (done.isEmpty && ready()) {
      for (final d in done) print(d);
    }
    if (done.isEmpty) {
      print(done);
    } else {
      for (final e in done) print(e);
    }
    if (done.isEmpty || other.isEmpty) {
      for (final f in done) print(f);
    }
    if (other.length > 1) {
      print(other);
    } else {
      for (final g in other) print(g);
    }
    await for (final h in events) {
      print(h);
    }
  }
}
''', []);
    });
  });
}
