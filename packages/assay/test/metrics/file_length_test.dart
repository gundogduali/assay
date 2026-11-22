import 'package:assay/assay.dart';
import 'package:test/test.dart';

void main() {
  group('the length of a file is', () {
    test('the number of its lines', () {
      expect(fileLengthOf('int a = 1;\nint b = 2;\nint c = 3;\n'), 3);
    });

    test('the same with and without a line terminator at its end', () {
      expect(fileLengthOf('int a = 1;\nint b = 2;'), 2);
      expect(fileLengthOf('int a = 1;\nint b = 2;\n'), 2);
    });

    test('counted with blank lines and comment lines', () {
      expect(
        fileLengthOf('''
// A comment.

/// A documentation comment.
int a = 1;

'''),
        5,
      );
    });

    test('the same whichever line terminator the file uses', () {
      expect(fileLengthOf('int a = 1;\r\nint b = 2;\r\n'), 2);
      expect(fileLengthOf('int a = 1;\rint b = 2;\r'), 2);
    });

    test('0 for an empty file', () {
      expect(fileLengthOf(''), 0);
    });

    test('1 for a file that is one line terminator', () {
      expect(fileLengthOf('\n'), 1);
    });
  });
}
