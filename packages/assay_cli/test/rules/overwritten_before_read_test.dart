import 'package:assay/assay.dart';
import 'package:test/test.dart';

import '../support/rule_harness.dart';
import '../support/text_places.dart';

void main() {
  const rule = OverwrittenBeforeRead();

  /// Asserts that the rule reports [source] exactly at [texts], each the
  /// first appearance of its text, in source order.
  Future<void> expectReported(String source, List<String> texts) async {
    expect(await violationsOf(rule, source), [
      for (final text in texts)
        isViolationOf(rule.name, rangeOfText(source, text)),
    ]);
  }

  group('overwritten_before_read declares', () {
    test('that it is an advisory Dart rule whose lowest preset is '
        'recommended, with a fix and without rule parameters of its own', () {
      expect(rule.name, 'overwritten_before_read');
      expect(rule.tier, Tier.advisory);
      expect(rule.scope, RuleScope.dart);
      expect(rule.lowestPreset, Preset.recommended);
      expect(rule.fix.description, 'Delete the write whose value is lost');
      expect(rule.parameterSchema.own, isEmpty);
    });

    test('a message and a how-to-fix text of one line each, and the address '
        'of its documentation page', () {
      expect(rule.message, isNot(contains('\n')));
      expect(rule.howToFix, isNot(contains('\n')));
      expect(rule.documentationAddress.pathSegments.last, rule.name);
    });
  });

  group('overwritten_before_read reports', () {
    test('a declared value that the next statement replaces, at the '
        'declaration, with the message and the how-to-fix text of the '
        'rule', () async {
      const source = '''
String label(String title) {
  var text = '';
  text = title;
  return text;
}
''';
      final violations = await violationsOf(rule, source);

      expect(violations, [
        isViolationOf(rule.name, rangeOfText(source, "text = ''")),
      ]);
      expect(violations.single.message, rule.message);
      expect(violations.single.howToFix, rule.howToFix);
    });

    test('an assignment replaced after statements that do not mention the '
        'variable, one whose new value reads other variables, a write that '
        'reads the variable itself, and writes in a case of a '
        'switch', () async {
      await expectReported(
        '''
int total(List<int> prices, int kind) {
  int sum;
  sum = prices.length;
  print(prices);
  final count = prices.length;
  sum = count * 2;
  sum = sum + 1;
  sum = 0;
  switch (kind) {
    case 1:
      var extra = 1;
      extra = 2;
      sum += extra;
  }
  return sum;
}
''',
        ['sum = prices.length', 'sum = sum + 1', 'extra = 1'],
      );
    });
  });

  group('overwritten_before_read does not report', () {
    test('a value read before it is replaced, one replaced in a branch '
        'only, and a new value that reads the old one', () async {
      await expectReported(r'''
int total(List<int> prices, bool fresh) {
  var sum = 0;
  print(sum);
  sum = 1;
  var count = 0;
  if (fresh) count = prices.length;
  count = count + 1;
  var label = 'a';
  label = '$label b';
  return sum + count + label.length;
}
''', []);
    });

    test('a variable that a closure or a local function mentions, a late '
        'one, a field and a parameter', () async {
      await expectReported('''
class Box {
  int size = 0;

  void grow(int by, List<void Function()> later) {
    size = 1;
    size = by;
    by = 2;
    by = 3;
    var seen = 0;
    later.add(() => print(seen));
    seen = 1;
    seen = 2;
    var read = 0;
    void show() => print(read);
    read = 1;
    show();
    read = 2;
    late var lazy = by * 2;
    lazy = 4;
    print(lazy);
    print(seen + read);
  }
}
''', []);
    });

    test('statements between the writes that can leave: a break, a '
        'continue, a return or a throw', () async {
      await expectReported('''
int scan(List<int> items) {
  var last = 0;
  for (final item in items) {
    last = item;
    if (item < 0) break;
    last = 0;
  }
  for (final item in items) {
    last = item;
    if (item.isEven) continue;
    last = 1;
  }
  var found = -1;
  for (final item in items) {
    found = item;
    if (item > 9) return found;
    found = 0;
  }
  return last + found;
}
''', []);
    });

    test('writes inside a try whose catch clause or finally block reads '
        'the variable', () async {
      await expectReported('''
Future<void> load(Future<void> Function() fetch) async {
  var state = 'idle';
  try {
    state = 'loading';
    await fetch();
    state = 'done';
  } finally {
    print(state);
  }
  var step = 0;
  try {
    step = 1;
    await fetch();
    step = 2;
  } on Exception {
    print(step);
  }
}
''', []);
    });
  });

  group("the fix of overwritten_before_read in assay's engine", () {
    test('deletes an assignment with its line, deletes the value of a '
        'declaration with a written type, and writes the inferred type '
        'where var stood', () async {
      expect(
        await fixedSource(rule, '''
int total(List<int> prices) {
  var sum = 0;
  sum = prices.length;
  int count = 1;
  count = prices.first;
  var size = <String>[];
  size = ['a'];
  var kept = 2;
  kept = 3;
  kept = 4;
  return sum + count + size.length + kept;
}
'''),
        '''
int total(List<int> prices) {
  int sum;
  sum = prices.length;
  int count;
  count = prices.first;
  var size = <String>[];
  size = ['a'];
  int kept;
  kept = 4;
  return sum + count + size.length + kept;
}
''',
      );
    });

    test('is not offered where the lost value runs code', () async {
      const source = '''
int fetch() => 1;

int total() {
  var sum = fetch();
  sum = 2;
  int count;
  count = fetch();
  count = 3;
  return sum + count;
}
''';
      expect(await fixedSource(rule, source), source);
    });
  });
}
