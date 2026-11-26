import 'package:assay/assay.dart';
import 'package:test/test.dart';

import '../support/parsed_source.dart';

void main() {
  /// The cognitive complexity of the function of [source] that is named
  /// with [name].
  int complexityOf(String source, [String name = 'f']) =>
      cognitiveComplexityOf(ParsedSource(source).function(name));

  group('the cognitive complexity of a function adds nothing for', () {
    test('a try and a finally, whose bodies stay at the level of the try, '
        'and a block of its own', () {
      expect(
        complexityOf('''
int f(int a, bool strict) {
  try {
    if (a > 0) return a;
  } finally {
    if (strict) print(a);
  }
  {
    if (a < 0) return -a;
  }
  return 0;
}
'''),
        3,
      );
    });

    test('shorthand: ??, ??=, ?., ?.., a ! after a value, await, return, '
        'throw and rethrow', () {
      expect(
        complexityOf('''
Future<int> f(int? a, String? text, Future<int> later) async {
  a ??= 1;
  final length = text?.length ?? 0;
  text?..trim()..isEmpty;
  final b = a! + length;
  if (b < 0) throw ArgumentError();
  try {
    return await later;
  } catch (error) {
    rethrow;
  }
}
'''),
        2,
      );
    });

    test('a break and a continue with no label', () {
      expect(
        complexityOf('''
int f(List<int> items) {
  var sum = 0;
  for (final item in items) {
    if (item < 0) continue;
    if (item > 100) break;
    sum += item;
  }
  return sum;
}
'''),
        5,
      );
    });

    test('an assert, its condition included', () {
      expect(
        complexityOf('''
int f(int a, int b) {
  assert(a > 0 && b > 0 ? a < b : a == b, 'a and b are out of order');
  return a + b;
}
'''),
        0,
      );
    });

    test('a cascade', () {
      expect(
        complexityOf('''
StringBuffer f(String a, String b) => StringBuffer()
  ..write(a)
  ..write(b);
'''),
        0,
      );
    });

    test('the || and the && of a pattern', () {
      expect(
        complexityOf('''
bool f(Object a) {
  if (a case 1 || 2) return true;
  switch (a) {
    case int _ && > 10:
      return true;
  }
  return false;
}
'''),
        2,
      );
    });

    test('a call of the function itself', () {
      expect(
        complexityOf('''
int f(int n) => n <= 1 ? 1 : n * f(n - 1);
'''),
        1,
      );
    });
  });

  group('a function declared inside another one', () {
    test('has a cognitive complexity of its own, counted from level 0, '
        'and adds nothing to the function around it', () {
      const source = '''
int f(List<int> items, bool sorted) {
  bool wanted(int item) {
    if (item < 0) return false;
    return item.isEven || item > 100;
  }

  if (sorted) {
    items.sort((a, b) => a < b ? -1 : 1);
  }
  return items.where(wanted).length;
}
''';

      expect(complexityOf(source), 1);
      expect(complexityOf(source, 'wanted'), 2);
      expect(complexityOf(source, '(a, b)'), 1);
    });
  });

  test('the initializers of a constructor count with its body, at level 0, '
      'and an assert among them adds nothing', () {
    expect(
      complexityOf('''
class Range {
  Range(int? low, int high, {bool open = false})
    : low = low ?? 0,
      high = open ? high - 1 : high,
      assert(high > 0 ? true : false) {
    if (this.low > this.high) throw ArgumentError();
  }

  final int low;
  final int high;
}
''', 'Range'),
      2,
    );
  });
}
