import 'package:assay_cli/assay_cli.dart';
import 'package:test/test.dart';

void main() {
  const style = ConsoleStyle.plain;

  group('running text', () {
    test('is broken between words so that no line is wider than 80 '
        'columns, and every later line starts below the first', () {
      final lines = style.wrapped(
        List.filled(30, 'word').join(' '),
        first: '  Next: ',
      );

      expect(lines, [
        '  Next: ${List.filled(14, 'word').join(' ')}',
        '        ${List.filled(14, 'word').join(' ')}',
        '        word word',
      ]);
      expect(lines.map((line) => line.length), everyElement(lessThan(81)));
    });

    test('fills a line to exactly 80 columns before it breaks', () {
      final exact = '${'a' * 37} ${'b' * 38}';

      expect(style.wrapped('$exact c', first: '    '), ['    $exact', '    c']);
    });

    test('never breaks a word, however long: a path stays whole', () {
      final path = 'lib/${'deep/' * 20}file.dart';

      expect(style.wrapped('See $path now.', first: '  '), [
        '  See',
        '  $path',
        '  now.',
      ]);
    });

    test('keeps what stands between two backticks on one line', () {
      final lines = style.wrapped(
        '${List.filled(13, 'word').join(' ')} `dart pub get --offline` and '
        'then `assay check`.',
        first: '    ',
      );

      expect(lines, [
        '    ${List.filled(13, 'word').join(' ')}',
        '    `dart pub get --offline` and then `assay check`.',
      ]);
    });

    test('starts later lines with what it is told to', () {
      expect(
        style.wrapped(
          List.filled(20, 'word').join(' '),
          first: '  ',
          rest: '      ',
        ),
        [
          '  ${List.filled(15, 'word').join(' ')}',
          '      ${List.filled(5, 'word').join(' ')}',
        ],
      );
    });

    test('colours the words of each line and not what the line starts '
        'with', () {
      expect(
        ConsoleStyle.terminal.wrapped(
          'one two',
          first: '    ',
          paint: ConsoleStyle.terminal.dim,
        ),
        ['    \x1B[2mone two\x1B[0m'],
      );
    });
  });

  group('the line that heads a block', () {
    test('has its chip in the column it is given', () {
      expect(
        style.heading('lib/a.dart', '[1]', column: 20),
        'lib/a.dart          [1]',
      );
    });

    test('keeps a title that reaches the column whole, and moves the chip '
        'two spaces behind it', () {
      expect(
        style.heading('lib/a_long_name.dart', '[1]', column: 20),
        'lib/a_long_name.dart  [1]',
      );
      expect(
        style.heading('lib/a_longer_name.dart', '[1]', column: 20),
        'lib/a_longer_name.dart  [1]',
      );
    });
  });

  group('the marks', () {
    test('are ASCII characters in the plain form', () {
      expect(
        [
          style.failMark,
          style.passMark,
          style.noticeMark,
          style.arrow,
          style.separator,
          style.times,
          style.onMark,
          style.offMark,
          style.differs,
        ],
        ['x', 'ok', '!', '->', ' * ', 'x', '+', '-', '!='],
      );
    });

    test('are the same Unicode characters in both forms for a terminal', () {
      for (final style in [
        ConsoleStyle.terminal,
        ConsoleStyle.terminalWithoutColour,
      ]) {
        expect(
          [
            style.failMark,
            style.passMark,
            style.noticeMark,
            style.arrow,
            style.separator,
            style.times,
            style.onMark,
            style.offMark,
            style.differs,
          ],
          ['✗', '✓', '!', '→', ' · ', '×', '●', '○', '≠'],
        );
      }
    });
  });
}
