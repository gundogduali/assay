import 'package:assay/assay.dart';
import 'package:test/test.dart';

import '../support/parsed_source.dart';

void main() {
  /// The cyclomatic complexity of the function of [source] that is named
  /// with [name].
  int complexityOf(String source, [String name = 'f']) =>
      cyclomaticComplexityOf(ParsedSource(source).function(name));

  group('the cyclomatic complexity of a function is 1', () {
    test('when it has no branch point', () {
      expect(
        complexityOf('''
int f(int a) {
  final b = a + 1;
  return b * 2;
}
'''),
        1,
      );
    });

    test('when it has no body', () {
      expect(
        complexityOf('''
abstract class Shape {
  double f();
}
'''),
        1,
      );
    });
  });

  group('the cyclomatic complexity of a function counts one for', () {
    test('an if, with or without an else', () {
      expect(
        complexityOf('''
int f(int a) {
  if (a > 0) {
    return 1;
  }
  if (a < -10) {
    return -1;
  } else {
    return 0;
  }
}
'''),
        3,
      );
    });

    test('each if of an else-if chain', () {
      expect(
        complexityOf('''
int f(int a) {
  if (a > 100) {
    return 3;
  } else if (a > 10) {
    return 2;
  } else if (a > 0) {
    return 1;
  } else {
    return 0;
  }
}
'''),
        4,
      );
    });

    test('an if with a case', () {
      expect(
        complexityOf('''
int f(Object a) {
  if (a case final int number) return number;
  return 0;
}
'''),
        2,
      );
    });

    test('a for loop', () {
      expect(
        complexityOf('''
int f(int a) {
  var sum = 0;
  for (var i = 0; i < a; i++) {
    sum += i;
  }
  return sum;
}
'''),
        2,
      );
    });

    test('a for-in loop, awaited or not', () {
      expect(
        complexityOf('''
Future<int> f(List<int> items, Stream<int> more) async {
  var sum = 0;
  for (final item in items) {
    sum += item;
  }
  await for (final item in more) {
    sum += item;
  }
  return sum;
}
'''),
        3,
      );
    });

    test('a while loop', () {
      expect(
        complexityOf('''
int f(int a) {
  var left = a;
  while (left > 10) {
    left -= 10;
  }
  return left;
}
'''),
        2,
      );
    });

    test('a do loop', () {
      expect(
        complexityOf('''
int f(int a) {
  var left = a;
  do {
    left -= 10;
  } while (left > 10);
  return left;
}
'''),
        2,
      );
    });

    test('each case of a switch statement, and nothing for its default', () {
      expect(
        complexityOf('''
String f(int a) {
  switch (a) {
    case 0:
      return 'none';
    case 1:
    case 2:
      return 'few';
    default:
      return 'many';
  }
}
'''),
        4,
      );
    });

    test('each case of a switch expression, and nothing for the case that '
        'is only a wildcard', () {
      expect(
        complexityOf('''
String f(int a) => switch (a) {
  0 => 'none',
  1 || 2 => 'few',
  _ => 'many',
};
'''),
        3,
      );
    });

    test('a wildcard case that has a type or a guard', () {
      expect(
        complexityOf('''
String f(Object a, bool loud) => switch (a) {
  int _ => 'number',
  _ when loud => 'OTHER',
  _ => 'other',
};
'''),
        3,
      );
    });

    test('each catch clause, and nothing for a finally', () {
      expect(
        complexityOf('''
int f(String text) {
  try {
    return int.parse(text);
  } on FormatException {
    return 0;
  } catch (error) {
    return -1;
  } finally {
    print(text);
  }
}
'''),
        3,
      );
    });

    test('a conditional expression', () {
      expect(
        complexityOf('''
int f(int a) => a > 0 ? a : -a;
'''),
        2,
      );
    });

    test('each &&', () {
      expect(
        complexityOf('''
bool f(int a, int b, int c) => a > 0 && b > 0 && c > 0;
'''),
        3,
      );
    });

    test('each ||', () {
      expect(
        complexityOf('''
bool f(int a, int b, int c) => a > 0 || b > 0 || c > 0;
'''),
        3,
      );
    });

    test('each ??', () {
      expect(
        complexityOf('''
int f(int? a, int? b) => a ?? b ?? 0;
'''),
        3,
      );
    });

    test('an if and a for inside a collection literal', () {
      expect(
        complexityOf('''
List<int> f(List<int> items, bool withZero) => [
  if (withZero) 0,
  for (final item in items) item * 2,
];
'''),
        3,
      );
    });

    test('a branch point in the initializers of a constructor', () {
      expect(
        complexityOf('''
class Range {
  Range(int? low, int? high) : low = low ?? 0, high = high ?? 100 {
    if (this.low > this.high) throw ArgumentError();
  }

  final int low;
  final int high;
}
''', 'Range'),
        4,
      );
    });

    test('every branch point of a function that nests them', () {
      expect(
        complexityOf('''
int f(List<int> items, bool strict) {
  var sum = 0;
  for (final item in items) {
    if (item < 0 && strict) {
      throw ArgumentError();
    } else if (item == 0) {
      continue;
    }
    sum += item > 100 ? 100 : item;
  }
  return sum;
}
'''),
        6,
      );
    });
  });

  group('the cyclomatic complexity of a function counts nothing for', () {
    test('an operator that is no branch point: ??=, ?., !, &, |', () {
      expect(
        complexityOf('''
int f(int? a, String? text, bool flag) {
  a ??= 1;
  final length = text?.length;
  final bits = a & 3 | 4;
  return !flag ? bits : length!;
}
'''),
        2,
      );
    });

    test('a || or a && inside a pattern', () {
      expect(
        complexityOf('''
bool f(Object a) {
  if (a case 1 || 2) return true;
  return false;
}
'''),
        2,
      );
    });

    test('a branch point of a function declared inside it, which has its '
        'own complexity', () {
      const source = '''
int f(List<int> items) {
  bool wanted(int item) {
    if (item < 0) return false;
    return item.isEven || item > 100;
  }

  return items.where(wanted).map((item) => item > 10 ? 10 : item).length;
}
''';

      expect(complexityOf(source), 1);
      expect(complexityOf(source, 'wanted'), 3);
      expect(complexityOf(source, '(item)'), 2);
    });
  });
}
