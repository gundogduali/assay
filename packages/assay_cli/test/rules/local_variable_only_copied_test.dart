import 'package:assay/assay.dart';
import 'package:test/test.dart';

import '../support/rule_harness.dart';
import '../support/text_places.dart';

void main() {
  const rule = LocalVariableOnlyCopied();

  /// Asserts that the rule reports [source] exactly at [texts], each the
  /// first appearance of its text.
  Future<void> expectReported(String source, List<String> texts) async {
    expect(await violationsOf(rule, source), [
      for (final text in texts)
        isViolationOf(rule.name, rangeOfText(source, text)),
    ]);
  }

  group('local_variable_only_copied declares', () {
    test('that it is an advisory Dart rule whose lowest preset is '
        'recommended, with a fix and without rule parameters of its own', () {
      expect(rule.name, 'local_variable_only_copied');
      expect(rule.tier, Tier.advisory);
      expect(rule.scope, RuleScope.dart);
      expect(rule.lowestPreset, Preset.recommended);
      expect(rule.fix.description, 'Give the value to the next variable');
      expect(rule.parameterSchema.own, isEmpty);
    });

    test('a message and a how-to-fix text of one line each, and the address '
        'of its documentation page', () {
      expect(rule.message, isNot(contains('\n')));
      expect(rule.howToFix, isNot(contains('\n')));
      expect(rule.documentationAddress.pathSegments.last, rule.name);
    });
  });

  group('local_variable_only_copied reports', () {
    test('a variable whose one use is the initializer of the next, at the '
        'variable, with the message and the how-to-fix text of the '
        'rule', () async {
      const source = '''
int total(List<int> values) {
  final sum = values.fold(0, (a, b) => a + b);
  final result = sum;
  return result * 2;
}
''';
      final violations = await violationsOf(rule, source);

      expect(violations, [
        isViolationOf(
          rule.name,
          rangeOfText(source, 'sum = values.fold(0, (a, b) => a + b)'),
        ),
      ]);
      expect(violations.single.message, rule.message);
      expect(violations.single.howToFix, rule.howToFix);
    });

    test('a var, a typed variable, an initializer in brackets, and a '
        'variable in a closure', () async {
      await expectReported(
        '''
void run(int seed) {
  var first = seed + 1;
  num second = (first);
  print(second);
  void later() {
    final inner = seed * 2;
    final copy = inner;
    print(copy);
  }
  later();
}
''',
        ['first = seed + 1', 'inner = seed * 2'],
      );
    });
  });

  group('local_variable_only_copied is silent for', () {
    test('a variable returned, passed on, tested or read in an assert, as '
        'one kept to look at in a debugger is', () async {
      await expectReported('''
import 'dart:developer';

int compute(int seed) {
  final value = seed * 3;
  return value;
}

void show(int seed) {
  final value = seed * 3;
  debugger(when: value > 10);
  final other = seed + 1;
  assert(other > 0);
  final shown = seed - 1;
  print(shown);
}
''', []);
    });

    test('a variable with a statement between it and the next, which holds '
        'the value as it was before that statement ran', () async {
      await expectReported('''
void grow(List<int> values) {
  final before = values.length;
  values.add(1);
  final count = before;
  print(count);
}
''', []);
    });

    test('a variable read again or written after the copy, or read as part '
        'of a larger value', () async {
      await expectReported(r'''
void run(int seed) {
  var first = seed;
  final second = first;
  first = 2;
  final third = seed + 1;
  final fourth = third;
  print('$second $fourth $third');
  final fifth = seed;
  final sixth = fifth + 1;
  print(sixth);
}
''', []);
    });

    test('a late variable on either side, and one of several declared '
        'together', () async {
      await expectReported(r'''
int expensive() => 42;

void run() {
  late final lazy = expensive();
  final eager = lazy;
  final now = expensive();
  late final later = now;
  final a = 1, b = 2;
  final sum = a;
  print('$eager $later $sum $b');
}
''', []);
    });
  });

  group("the fix of local_variable_only_copied in assay's engine", () {
    test('gives the value to the next variable and deletes the first, where '
        'neither writes a type or both write the same', () async {
      expect(
        await fixedSource(rule, '''
void run(int seed) {
  final sum = seed + 1;
  final result = sum;
  print(result);
  final num start = seed;
  final num copy = start;
  print(copy);
}
'''),
        '''
void run(int seed) {
  final result = seed + 1;
  print(result);
  final num copy = seed;
  print(copy);
}
''',
      );
    });

    test('is not offered where only one declaration writes a type, or the '
        'two write other types, or a comment stands before the '
        'first', () async {
      const source = r'''
T made<T>() => throw UnimplementedError();

void run(int seed) {
  final value = made();
  final int typed = value;
  final num wide = seed;
  final inferred = wide;
  final num again = seed;
  final Object other = again;
  // The seed, once more.
  final copied = seed;
  final last = copied;
  print('$typed $inferred $other $last');
}
''';
      expect(await violationsOf(rule, source), hasLength(4));
      expect(await fixedSource(rule, source), source);
    });
  });
}
