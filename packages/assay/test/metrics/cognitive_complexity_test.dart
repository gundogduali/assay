import 'package:assay/assay.dart';
import 'package:test/test.dart';

import '../support/parsed_source.dart';

void main() {
  /// The cognitive complexity of the function of [source] that is named
  /// with [name].
  int complexityOf(String source, [String name = 'f']) =>
      cognitiveComplexityOf(ParsedSource(source).function(name));

  group('the cognitive complexity of a function is 0', () {
    test('when its flow has no break', () {
      expect(
        complexityOf('''
int f(int a) {
  final b = a + 1;
  return b * 2;
}
'''),
        0,
      );
    });

    test('when it has no body', () {
      expect(
        complexityOf('''
abstract class Shape {
  double f();
}
'''),
        0,
      );
    });
  });

  group('the cognitive complexity of a function adds 1 and its level for', () {
    test('an if, with or without a case', () {
      expect(
        complexityOf('''
int f(Object a) {
  if (a case final int number) return number;
  if (a is String) {
    if (a.isEmpty) return 0;
  }
  return 1;
}
'''),
        4,
      );
    });

    test('an if element of a collection literal', () {
      expect(
        complexityOf('''
List<int> f(int a, bool more) {
  if (more) {
    return [if (a > 0) a];
  }
  return [if (a > 0) a];
}
'''),
        4,
      );
    });

    test('a conditional expression, whose two values stand one level '
        'deeper', () {
      expect(
        complexityOf('''
int f(int a, bool round) => round ? (a > 0 ? a : 0) : -a;
'''),
        3,
      );
    });

    test('a switch statement as a whole, whatever its cases, whose bodies '
        'stand one level deeper', () {
      expect(
        complexityOf('''
String f(int a, bool loud) {
  switch (a) {
    case 0:
      return 'none';
    case 1:
    case 2:
      if (loud) return 'FEW';
      return 'few';
    default:
      return 'many';
  }
}
'''),
        3,
      );
    });

    test('a switch expression as a whole, whose values stand one level '
        'deeper, and nothing for the case that is only a wildcard', () {
      expect(
        complexityOf('''
String f(int a, bool loud) => switch (a) {
  0 => 'none',
  1 || 2 => loud ? 'FEW' : 'few',
  _ => 'many',
};
'''),
        3,
      );
    });

    test('a for loop and a for-in loop, awaited or not', () {
      expect(
        complexityOf('''
Future<int> f(List<int> items, Stream<int> more) async {
  var sum = 0;
  for (var i = 0; i < items.length; i++) {
    for (final item in items) {
      sum += item * i;
    }
  }
  await for (final item in more) {
    sum += item;
  }
  return sum;
}
'''),
        4,
      );
    });

    test('a while loop and a do loop', () {
      expect(
        complexityOf('''
int f(int a) {
  var left = a;
  while (left > 10) {
    do {
      left -= 3;
    } while (left > 20);
  }
  return left;
}
'''),
        3,
      );
    });

    test('a for element of a collection literal, and an if element inside '
        'it one level deeper', () {
      expect(
        complexityOf('''
List<int> f(List<int> items) => [
  for (final item in items)
    if (item > 0) item,
];
'''),
        3,
      );
    });

    test('a catch clause, with or without on, and one inside a loop one '
        'level deeper', () {
      expect(
        complexityOf('''
int f(List<String> texts) {
  var sum = 0;
  try {
    sum = int.parse(texts.first);
  } on FormatException {
    sum = -1;
  }
  for (final text in texts) {
    try {
      sum += int.parse(text);
    } catch (error) {
      sum -= 1;
    }
  }
  return sum;
}
'''),
        4,
      );
    });
  });

  group('the cognitive complexity of a function adds 1, whatever the level, '
      'for', () {
    test('each else if, which continues the chain at the level of its first '
        'if, and an else', () {
      expect(
        complexityOf('''
int f(int a, bool strict) {
  if (strict) {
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
  return a;
}
'''),
        6,
      );
    });

    test('an else of an if element, and an else if element', () {
      expect(
        complexityOf('''
List<String> f(int a) => [
  if (a > 10) 'many' else if (a > 0) 'some' else 'none',
];
'''),
        3,
      );
    });

    test('each run of && or of || in one logical expression, read from left '
        'to right, with parentheses and ! between', () {
      const source = '''
bool and(bool a, bool b, bool c) => a && b && c;
bool andOr(bool a, bool b, bool c) => a && b || c;
bool orAndOr(bool a, bool b, bool c, bool d) => a || b && c || d;
bool between(bool a, bool b, bool c, bool d) => !(a && b) && !(c && !d);
bool nested(bool a, bool b, bool c) {
  if (a) {
    while (b) {
      return a || b || c;
    }
  }
  return false;
}
''';

      expect(complexityOf(source, 'and'), 1);
      expect(complexityOf(source, 'andOr'), 2);
      expect(complexityOf(source, 'orAndOr'), 3);
      expect(complexityOf(source, 'between'), 1);
      expect(complexityOf(source, 'nested'), 4);
    });

    test('a logical expression of its own inside another one, such as an '
        'argument', () {
      expect(
        complexityOf('''
bool f(bool a, bool b, bool Function(bool) test) => a && test(a || b);
'''),
        2,
      );
    });

    test('a break or a continue to a label', () {
      expect(
        complexityOf('''
int f(List<List<int>> rows) {
  var sum = 0;
  rows:
  for (final row in rows) {
    for (final cell in row) {
      if (cell < 0) continue rows;
      if (cell == 0) break rows;
      sum += cell;
    }
  }
  return sum;
}
'''),
        11,
      );
    });
  });

  group('the level of a construct', () {
    test('is one deeper in an else than at its if', () {
      expect(
        complexityOf('''
int f(int a, bool strict) {
  if (a > 0) {
    return 1;
  } else {
    if (strict) {
      return -1;
    }
  }
  return 0;
}
'''),
        4,
      );
    });

    test('is that of its statement in what an if tests, what a switch tests '
        'and what a loop iterates', () {
      expect(
        complexityOf('''
int f(List<int> items, bool a, bool b) {
  if (a ? b : !b) {
    return 0;
  }
  for (final item in a ? items : const <int>[]) {
    return item;
  }
  switch (b ? 1 : 2) {
    case 1:
      return 1;
  }
  while (a ? b : false) {}
  do {} while (b ? a : false);
  return -1;
}
'''),
        10,
      );
    });

    test('is that of its switch in the pattern and the guard of a case', () {
      expect(
        complexityOf('''
String f(Object a, bool loud) => switch (a) {
  int number when loud ? number > 0 : number > 10 => 'big',
  _ => 'other',
};
'''),
        2,
      );
    });
  });
}
