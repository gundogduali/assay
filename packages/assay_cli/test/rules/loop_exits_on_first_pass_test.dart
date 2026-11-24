import 'package:assay/assay.dart';
import 'package:test/test.dart';

import '../support/rule_harness.dart';
import '../support/text_places.dart';

void main() {
  const rule = LoopExitsOnFirstPass();

  /// Asserts that the rule reports [source] exactly at [texts], each the
  /// first appearance of its text, in source order.
  Future<void> expectReported(String source, List<String> texts) async {
    expect(await violationsOf(rule, source), [
      for (final text in texts)
        isViolationOf(rule.name, rangeOfText(source, text)),
    ]);
  }

  group('loop_exits_on_first_pass declares', () {
    test('that it is an advisory Dart rule whose lowest preset is '
        'recommended, without a fix and without rule parameters of its '
        'own', () {
      expect(rule.name, 'loop_exits_on_first_pass');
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

  group('loop_exits_on_first_pass reports', () {
    test(
      'a for-in loop whose body tests its element and then breaks, at the '
      'break, with the message and the how-to-fix text of the rule',
      () async {
        const source = '''
void mark(List<int> items, Set<int> seen) {
  for (final item in items) {
    if (item.isEven) seen.add(item);
    break;
  }
}
''';
        final violations = await violationsOf(rule, source);

        expect(violations, [
          isViolationOf(rule.name, rangeOfText(source, 'break;')),
        ]);
        expect(violations.single.message, rule.message);
        expect(violations.single.howToFix, rule.howToFix);
      },
    );

    test('a while loop that returns, a for loop without an update that '
        'throws, a for-in loop that returns something else than its '
        'element, a rethrow, and a continue of an outer loop', () async {
      await expectReported(
        r'''
int first(List<int> items, Iterator<int> cursor) {
  while (cursor.moveNext()) {
    print(cursor.current);
    return cursor.current;
  }
  var at = 0;
  for (; at < items.length;) {
    throw StateError('at $at');
  }
  for (final item in items) {
    if (item > 0) print(item);
    return 0;
  }
  try {
    print(items);
  } on StateError {
    for (final item in items) {
      print(item);
      rethrow;
    }
  }
  outer:
  for (final item in items) {
    for (final other in items) {
      print(item + other);
      continue outer;
    }
  }
  return -1;
}
''',
        [
          'return cursor.current;',
          r"throw StateError('at $at');",
          'return 0;',
          'rethrow;',
          'continue outer;',
        ],
      );
    });
  });

  group('loop_exits_on_first_pass does not report', () {
    test('a loop that leaves only under a condition, and one that can start '
        'its next pass before it leaves, with or without a label', () async {
      await expectReported('''
int find(List<int> items) {
  for (final item in items) {
    if (item < 0) return item;
  }
  for (final item in items) {
    if (item.isEven) continue;
    return item;
  }
  outer:
  for (final item in items) {
    for (final other in items) {
      if (other == item) continue outer;
    }
    break;
  }
  return 0;
}
''', []);
    });

    test('a do loop, while (true), for (;;), a for loop with an update, '
        'which the analyzer reports, and a for-in loop that takes its first '
        'element: it returns it or a value made from it, or uses it without '
        'an if or a switch of its own and breaks', () async {
      await expectReported('''
String? firstName(List<String> names, bool Function() ready) {
  do {
    if (ready()) break;
    print(names);
    break;
  } while (true);
  while (true) {
    print(names);
    break;
  }
  for (;;) {
    print(names);
    break;
  }
  for (var i = 0; i < names.length; i++) {
    return names[i];
  }
  for (final name in names) {
    return name;
  }
  for (final name in names) return name.toUpperCase();
  for (final name in names) {
    final upper = name.toUpperCase();
    print(upper);
    break;
  }
  for (final name in names) {
    for (final other in names) {
      if (other == name) print(other);
    }
    break;
  }
  return null;
}
''', []);
    });

    test('a leaving statement in a closure or a switch in the body, and a '
        'continue of the loop itself', () async {
      await expectReported('''
void run(List<int> items, List<void Function()> later) {
  for (final item in items) {
    later.add(() {
      return;
    });
  }
  for (final item in items) {
    switch (item) {
      case 0:
        break;
    }
  }
  for (final item in items) {
    print(item);
    continue;
  }
}
''', []);
    });
  });
}
