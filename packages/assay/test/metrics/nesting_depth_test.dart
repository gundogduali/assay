import 'package:assay/assay.dart';
import 'package:test/test.dart';

import '../support/parsed_source.dart';

void main() {
  /// The nesting depth of the function of [source] that is named with
  /// [name].
  int depthOf(String source, [String name = 'f']) =>
      nestingDepthOf(ParsedSource(source).function(name));

  group('the nesting depth of a function is 0', () {
    test('when it has no control-flow statement', () {
      expect(
        depthOf('''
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
        depthOf('''
abstract class Shape {
  double f();
}
'''),
        0,
      );
    });
  });

  group('the nesting depth of a function counts one level for', () {
    test('an if, with or without braces', () {
      expect(
        depthOf('''
int f(int a) {
  if (a > 0) {
    return 1;
  }
  return 0;
}
'''),
        1,
      );
      expect(
        depthOf('''
int f(int a) {
  if (a > 0) return 1;
  return 0;
}
'''),
        1,
      );
    });

    test('a for loop and a for-in loop', () {
      expect(
        depthOf('''
void f(List<int> items) {
  for (var i = 0; i < items.length; i++) {
    for (final item in items) {
      print(item + i);
    }
  }
}
'''),
        2,
      );
    });

    test('a while loop and a do loop', () {
      expect(
        depthOf('''
void f(int a) {
  var left = a;
  while (left > 0) {
    do {
      left -= 3;
    } while (left.isOdd);
  }
}
'''),
        2,
      );
    });

    test('a switch statement, whose cases are all one level inside it', () {
      expect(
        depthOf('''
String f(int a) {
  switch (a) {
    case 0:
      return 'none';
    case 1:
      return 'one';
    default:
      return 'many';
  }
}
'''),
        1,
      );
    });

    test('a try statement, whose catch clauses and finally are at the '
        'depth of its body', () {
      expect(
        depthOf('''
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
        1,
      );
    });

    test('each statement of a nest, whatever its kind', () {
      expect(
        depthOf('''
void f(List<String> texts) {
  for (final text in texts) {
    try {
      switch (text.length) {
        case 0:
          if (text.isEmpty) {
            print(text);
          }
      }
    } catch (error) {
      print(error);
    }
  }
}
'''),
        4,
      );
    });
  });

  group('the nesting depth of a function is', () {
    test('the depth of its deepest place', () {
      expect(
        depthOf('''
void f(int a, int b) {
  if (a > 0) {
    print(a);
  }
  while (b > 0) {
    if (b.isEven) {
      for (var i = 0; i < b; i++) {
        print(i);
      }
    }
    b--;
  }
  if (a > b) {
    print(b);
  }
}
'''),
        3,
      );
    });

    test('the same for an else if as for the if it continues', () {
      expect(
        depthOf('''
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
        1,
      );
    });

    test('one deeper for a statement in an else, and in an else if', () {
      expect(
        depthOf('''
void f(int a) {
  if (a > 0) {
    print(a);
  } else {
    while (a < 0) {
      a++;
    }
  }
}
'''),
        2,
      );
      expect(
        depthOf('''
void f(int a) {
  if (a > 0) {
    print(a);
  } else if (a < 0) {
    while (a < 0) {
      a++;
    }
  }
}
'''),
        2,
      );
    });

    test('one deeper for a statement in a catch clause or in a '
        'finally', () {
      expect(
        depthOf('''
void f(String text) {
  try {
    print(int.parse(text));
  } catch (error) {
    if (text.isEmpty) print(error);
  }
}
'''),
        2,
      );
      expect(
        depthOf('''
void f(String text) {
  try {
    print(int.parse(text));
  } finally {
    if (text.isEmpty) print(text);
  }
}
'''),
        2,
      );
    });
  });

  group('the nesting depth of a function counts no level for', () {
    test('a block that belongs to no control-flow statement', () {
      expect(
        depthOf('''
void f(int a) {
  {
    {
      print(a);
    }
  }
}
'''),
        0,
      );
    });

    test('an expression or an element of a collection literal: a '
        'conditional expression, a switch expression, an if and a for in a '
        'list', () {
      expect(
        depthOf('''
List<String> f(List<int> items, bool all) => [
  for (final item in items)
    if (all || item > 0)
      item.isEven ? switch (item) { 0 => 'zero', _ => 'even' } : 'odd',
];
'''),
        0,
      );
    });

    test('a function declared inside it, whose statements have their own '
        'depth from 0', () {
      const source = '''
void f(List<int> items) {
  if (items.isNotEmpty) {
    items.forEach((item) {
      if (item > 0) {
        for (var i = 0; i < item; i++) {
          print(i);
        }
      }
    });
  }

  void report() {
    while (items.isNotEmpty) {
      items.removeLast();
    }
  }
}
''';

      expect(depthOf(source), 1);
      expect(depthOf(source, '(item)'), 2);
      expect(depthOf(source, 'report'), 1);
    });
  });
}
