/// Which coverage-ignore comments a Dart source text holds and which lines
/// they take out of the coverage count, by the grammar the `coverage`
/// package honours, from the text in memory.
library;

import 'package:assay_cli/src/coverage/coverage_ignores.dart';
import 'package:test/test.dart';

/// The text of a file of [lines], each ended by a line break.
String _textOf(List<String> lines) => lines.map((line) => '$line\n').join();

/// The comments of [lines], each as `<kind> <line>:<column>`.
List<String> _ignoresIn(List<String> lines) => [
  for (final ignore in coverageIgnoresOf(_textOf(lines)))
    '${ignore.kind.name} ${ignore.line}:${ignore.column}',
];

/// The lines that the comments of [lines] take out of the count.
Set<int> _takenOutOf(List<String> lines) =>
    linesTakenOut(coverageIgnoresOf(_textOf(lines)));

void main() {
  group('a coverage-ignore comment', () {
    test('of each kind is found at its line and column', () {
      final lines = [
        'int a = f(); // coverage:ignore-line',
        '// coverage:ignore-start',
        'int b = f();',
        '  // coverage:ignore-end',
        '// coverage:ignore-file',
      ];
      expect(_ignoresIn(lines), [
        'line 1:14',
        'start 2:1',
        'end 4:3',
        'file 5:1',
      ]);
    });

    test('is found without a space after the slashes, after a third '
        'slash, and with words after it', () {
      final lines = [
        'f(); //coverage:ignore-line',
        'f(); /// coverage:ignore-line',
        'f(); // coverage:ignore-line because it only logs',
        'f(); // coverage:ignore-line  ',
      ];
      expect(_ignoresIn(lines), [
        'line 1:6',
        'line 2:7',
        'line 3:6',
        'line 4:6',
      ]);
    });

    test('is not found with anything but words and spaces after it, with '
        'a space inside it, in other letters, or in a block comment', () {
      final lines = [
        'f(); // coverage:ignore-line, because',
        'f(); // coverage:ignore-line.',
        'f(); // coverage: ignore-line',
        'f(); // Coverage:ignore-line',
        'f(); // COVERAGE:IGNORE-LINE',
        'f(); /* coverage:ignore-line */',
        "f('// coverage:ignore-line');",
      ];
      expect(_ignoresIn(lines), isEmpty);
    });

    test('is found in any text of the line, as the coverage package reads '
        'lines and not comments: the text of a string as well', () {
      final lines = ["const text = '''", '// coverage:ignore-line', "''';"];
      expect(_ignoresIn(lines), ['line 2:1']);
    });

    test('is found where the word after its kind runs on', () {
      expect(_ignoresIn(['f(); // coverage:ignore-lines']), ['line 1:6']);
    });

    test('is not looked for in a text without the words', () {
      expect(coverageIgnoresOf('int a = 1;\n'), isEmpty);
    });
  });

  group('the lines taken out of the count', () {
    test('are its own line for a comment of one line', () {
      final lines = ['f();', 'f(); // coverage:ignore-line', 'f();'];
      expect(_takenOutOf(lines), {2});
    });

    test('are the lines of a region, its two comments included', () {
      final lines = [
        'f();',
        'f(); // coverage:ignore-start',
        'f();',
        'f(); // coverage:ignore-end',
        'f();',
      ];
      expect(_takenOutOf(lines), {2, 3, 4});
    });

    test('are every line for a comment for the whole file, wherever it '
        'is', () {
      final lines = ['f();', 'f();', 'f(); // coverage:ignore-file'];
      expect(_takenOutOf(lines), {1, 2, 3});
    });

    test('are none for a start without an end, nor for an end without a '
        'start, which the coverage package refuses', () {
      expect(
        _takenOutOf(['// coverage:ignore-start', 'f();', 'f();']),
        isEmpty,
      );
      expect(_takenOutOf(['f();', '// coverage:ignore-end', 'f();']), isEmpty);
    });

    test('of a start that another start follows before an end begin at '
        'the second', () {
      final lines = [
        '// coverage:ignore-start',
        'f();',
        '// coverage:ignore-start',
        'f();',
        '// coverage:ignore-end',
        'f();',
      ];
      expect(_takenOutOf(lines), {3, 4, 5});
    });

    test('of a comment of one line inside a region are taken out as well, '
        'whether the region ends or not', () {
      final lines = [
        '// coverage:ignore-start',
        'f(); // coverage:ignore-line',
        'f();',
      ];
      expect(_ignoresIn(lines), ['start 1:1', 'line 2:6']);
      expect(_takenOutOf(lines), {2});
    });

    test('count lines as the analyzer does, at each kind of line break', () {
      const text = 'f();\r\nf(); // coverage:ignore-line\rf();\n';
      expect(linesTakenOut(coverageIgnoresOf(text)), {2});
    });
  });
}
