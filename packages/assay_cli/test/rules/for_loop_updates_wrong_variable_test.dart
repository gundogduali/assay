import 'package:assay/assay.dart';
import 'package:test/test.dart';

import '../support/rule_harness.dart';
import '../support/text_places.dart';

void main() {
  const rule = ForLoopUpdatesWrongVariable();

  /// Asserts that the rule reports [source] exactly at [texts], each the
  /// first appearance of its text, in source order.
  Future<void> expectReported(String source, List<String> texts) async {
    expect(await violationsOf(rule, source), [
      for (final text in texts)
        isViolationOf(rule.name, rangeOfText(source, text)),
    ]);
  }

  group('for_loop_updates_wrong_variable declares', () {
    test('that it is a blocking Dart rule whose lowest preset is '
        'recommended, without a fix and without rule parameters of its '
        'own', () {
      expect(rule.name, 'for_loop_updates_wrong_variable');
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

  group('for_loop_updates_wrong_variable reports', () {
    test('a loop whose update changes another variable than the one its '
        'condition tests, at the update, with the message and the how-to-fix '
        'text of the rule', () async {
      const source = '''
int sum(List<int> items, int n) {
  var total = 0;
  var j = 0;
  for (var i = 0; i < n; j++) {
    total += items[j];
  }
  return total;
}
''';
      final violations = await violationsOf(rule, source);

      expect(violations, [
        isViolationOf(rule.name, rangeOfText(source, 'j++')),
      ]);
      expect(violations.single.message, rule.message);
      expect(violations.single.howToFix, rule.howToFix);
    });

    test('a condition on the length of a list the body does not mention, a '
        'nested loop that updates the outer variable, and several updates '
        'that all miss', () async {
      await expectReported(
        '''
void walk(List<List<int>> rows, List<int> sizes) {
  for (var row = 0; row < rows.length; row++) {
    for (var column = 0; column < rows.length; row += 1) {
      print(column);
    }
  }
  var a = 0;
  var b = 0;
  for (var k = 0; k < sizes.length; a++, b += 2) {
    print(a + b);
  }
}
''',
        ['row += 1', 'a++, b += 2'],
      );
    });
  });

  group('for_loop_updates_wrong_variable does not report', () {
    test('a loop whose update or body changes what the condition tests, and '
        'one whose update changes one of two tested variables', () async {
      await expectReported('''
void walk(List<int> items, int n) {
  for (var i = 0; i < n; i++) {}
  var j = 0;
  for (var i = 0; i < n; j++) {
    i += 2;
  }
  for (var low = 0, high = n; low < high; high--) {}
  var node = 0;
  for (var steps = 0; node < n; steps++) {
    node = items[node];
  }
}
''', []);
    });

    test('a loop whose body can leave it or pause: a break, a return, a '
        'throw, a continue and a yield', () async {
      await expectReported('''
int find(List<int> items, int n) {
  var j = 0;
  for (var i = 0; i < n; j++) {
    if (items[j] == 0) break;
  }
  for (var i = 0; i < n; j++) {
    if (items[j] == 1) return j;
  }
  for (var i = 0; i < n; j++) {
    if (items[j] == 2) throw StateError('two');
  }
  for (var i = 0; i < n; j++) {
    if (items[j] == 3) continue;
  }
  return j;
}

Iterable<int> counted(int n) sync* {
  var j = 0;
  for (var i = 0; i < n; j++) {
    yield j;
  }
}
''', []);
    });

    test('a condition that calls code or reads a getter, a closure that '
        'writes or reads a tested variable, and a list the body changes '
        'or hands on', () async {
      await expectReported('''
class Cursor {
  int _at = 0;
  int get at => _at;
  bool next() => ++_at < 10;
}

void walk(Cursor cursor, List<int> items, int n) {
  var j = 0;
  for (var i = 0; cursor.next(); j++) {}
  for (var i = 0; cursor.at < n; j++) {}
  var limit = 0;
  void raise() => limit++;
  for (var i = 0; i < limit; j++) {
    raise();
  }
  var seen = 0;
  final read = () => seen;
  for (; seen < n; j++) {
    read();
  }
  for (var i = 0; i < items.length; j++) {
    items.removeLast();
  }
  for (var i = 0; i < items.length; j++) {
    print(items);
  }
}
''', []);
    });

    test('an update that calls code or writes a field, a loop without a '
        'condition or without an update, and a condition without a local '
        'variable', () async {
      const source = '''
class Counter {
  int count = 0;
  static const limit = 3;

  void run(Iterator<int> items, int n) {
    for (var i = 0; i < n; items.moveNext()) {}
    for (var i = 0; i < n; count++) {}
    var j = 0;
    for (var i = 0;; j++) {
      if (j > n) break;
    }
    for (var i = 0; i < n;) {
      i++;
    }
    for (; limit > 2; j++) {}
  }
}
''';
      expect(await violationsOf(rule, source), isEmpty);
    });
  });
}
