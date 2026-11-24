import 'package:assay/assay.dart';
import 'package:test/test.dart';

import '../support/rule_harness.dart';
import '../support/text_places.dart';

void main() {
  const rule = EmptyBlock();

  /// Asserts that the rule reports [source] exactly at [places], each the
  /// first `{}` within the first appearance of its context, in source
  /// order.
  Future<void> expectReported(String source, List<String> places) async {
    expect(await violationsOf(rule, source), [
      for (final inside in places)
        isViolationOf(rule.name, rangeOfText(source, '{}', inside: inside)),
    ]);
  }

  group('empty_block declares', () {
    test('that it is an advisory Dart rule whose lowest preset is strict, '
        'without a fix and without rule parameters of its own', () {
      expect(rule.name, 'empty_block');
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

  group('empty_block reports', () {
    test('the empty block of an if, with the message and the how-to-fix text '
        'of the rule', () async {
      const source = '''
void save(bool ready) {
  if (ready) {}
}
''';
      final violations = await violationsOf(rule, source);

      expect(violations, [isViolationOf(rule.name, rangeOfText(source, '{}'))]);
      expect(violations.single.message, rule.message);
      expect(violations.single.howToFix, rule.howToFix);
    });

    test('an empty else, a block that stands alone, an empty try and finally '
        'block, and the bodies of loops that do nothing', () async {
      await expectReported(
        '''
void save(bool ready, List<int> items, int n) {
  if (ready) {
    print(items);
  } else {}
  {}
  try {} finally {}
  try {
    print(n);
  } finally {}
  for (final item in items) {}
  for (var i = 0; i < n; i++) {}
  while (ready) {}
  do {} while (n > 2);
}
''',
        [
          'else {}',
          '  {}\n',
          'try {} finally',
          'finally {}\n  try {',
          '} finally {}\n  for',
          'in items) {}',
          'i++) {}',
          'while (ready) {}',
          'do {}',
        ],
      );
    });
  });

  group('empty_block does not report', () {
    test('a block with a comment, function bodies of every kind, a catch '
        'clause, an if whose both branches are empty, and the first branch '
        'of an if with an else, which tells a case that needs '
        'nothing', () async {
      await expectReported('''
class Box {
  Box() {}

  void open() {}

  void close() {
    // Nothing to release.
  }
}

void save(bool ready, List<void Function()> later) {
  if (ready) {
    // The cache is warm already.
  }
  later.add(() {});
  try {
    print(ready);
  } on FormatException {}
  if (ready) {} else {}
  if (ready) {
  } else if (later.isEmpty) {
    print(later);
  } else {
    throw StateError('no case');
  }
  if (later.isEmpty) {} else {
    print(later);
  }
}
''', []);
    });

    test('loops that poll, drain or move a variable on: a condition that '
        'calls code, an await for, a for-in over a value that runs code, '
        'and a for loop that updates a variable it does not declare or '
        'calls code', () async {
      await expectReported('''
Future<void> wait(
  Iterator<int> cursor,
  Stream<int> events,
  List<int> items,
  bool Function() ready,
) async {
  while (cursor.moveNext()) {}
  do {} while (!ready());
  await for (final _ in events) {}
  for (final _ in items.map(print)) {}
  var at = 0;
  for (; at < items.length && items[at] != 0; at++) {}
  for (var i = 0; i < items.length; at++) {}
  for (var i = 0; ready(); i++) {}
  print(at);
}
''', []);
    });
  });
}
