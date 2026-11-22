import 'package:assay/assay.dart';
import 'package:test/test.dart';

import '../support/parsed_source.dart';

void main() {
  /// The length of the function of [source] that is named with [name].
  int lengthOf(String source, [String name = 'f']) {
    final parsed = ParsedSource(source);
    return functionLengthOf(parsed.function(name), parsed.lineInfo);
  }

  group('the length of a function counts', () {
    test('every line of its body that carries code, from the opening brace '
        'to the closing one', () {
      expect(
        lengthOf('''
int f(int a) {
  final b = a + 1;
  return b * 2;
}
'''),
        4,
      );
    });

    test('a body on one line as one line', () {
      expect(lengthOf('void f() {}\n'), 1);
      expect(lengthOf('int f(int a) => a + 1;\n'), 1);
    });

    test('every line of an expression body, from its arrow on', () {
      expect(
        lengthOf('''
int f(int a) =>
    a +
    1;
'''),
        3,
      );
    });

    test('a line that carries code before a comment', () {
      expect(
        lengthOf('''
int f(int a) {
  final b = a + 1; // One more.
  return b * 2; /* Twice. */
}
'''),
        4,
      );
    });

    test('every line of a string that runs over several lines, a blank one '
        'too', () {
      expect(
        lengthOf("""
String f() {
  return '''
first

third
''';
}
"""),
        7,
      );
    });

    test('the lines of a function declared inside it, which has its own '
        'length as well', () {
      const source = '''
int f(List<int> items) {
  int twice(int item) {
    return item * 2;
  }

  return items.map((item) {
    return twice(item);
  }).length;
}
''';

      expect(lengthOf(source), 8);
      expect(lengthOf(source, 'twice'), 3);
      expect(lengthOf(source, '(item)'), 3);
    });
  });

  group('the length of a function does not count', () {
    test('a blank line', () {
      expect(
        lengthOf('''
int f(int a) {

  final b = a + 1;

  return b * 2;

}
'''),
        4,
      );
    });

    test('a line that holds only a comment, of any kind', () {
      expect(
        lengthOf('''
int f(int a) {
  // An end-of-line comment.
  final b = a + 1;
  /* A block comment
     over two lines. */
  /// A documentation comment.
  return b * 2;
}
'''),
        4,
      );
    });

    test('what stands before the body: annotations, a signature over '
        'several lines', () {
      expect(
        lengthOf('''
/// Adds.
@deprecated
int f(
  int a,
  int b,
) {
  return a + b;
}
'''),
        3,
      );
    });

    test('the initializers of a constructor', () {
      expect(
        lengthOf('''
class Range {
  Range(int low, int high)
    : low = low,
      high = high {
    check();
  }

  final int low;
  final int high;

  void check() {}
}
''', 'Range'),
        3,
      );
    });
  });

  test('the length of a function with no body is 0', () {
    expect(
      lengthOf('''
abstract class Shape {
  double f();
}
'''),
      0,
    );
  });
}
