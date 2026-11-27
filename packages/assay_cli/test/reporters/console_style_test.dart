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

  group('the width of a text', () {
    test('is counted in the columns a terminal gives its characters: two '
        'for a wide one, none for a mark that joins the character before '
        'it, and none for an escape code of the style', () {
      expect(ConsoleStyle.columnsOf('lib/a.dart'), 10);
      expect(ConsoleStyle.columnsOf('日本語'), 6);
      expect(ConsoleStyle.columnsOf('😀'), 2);
      expect(ConsoleStyle.columnsOf('e\u0301'), 1);
      expect(ConsoleStyle.columnsOf('é — ✓'), 5);
      expect(ConsoleStyle.columnsOf(ConsoleStyle.terminal.red('x y')), 3);
    });

    test('puts the chip of a heading in its column behind a title with '
        'wide characters', () {
      expect(
        style.heading('lib/日本語😀.dart', '[1]', column: 20),
        'lib/日本語😀.dart${' ' * 3}[1]',
      );
      expect(
        style.heading('lib/a_b_c_d_.dart', '[1]', column: 20),
        'lib/a_b_c_d_.dart   [1]',
      );
    });

    test('breaks running text where the columns are used up, whatever '
        'colours what the first line starts with', () {
      const terminal = ConsoleStyle.terminal;
      final words = List.filled(20, 'word').join(' ');

      final plain = style.wrapped(words, first: '  + ');
      final coloured = terminal.wrapped(
        words,
        first: '  ${terminal.green('+')} ',
      );

      expect(plain, [
        '  + ${List.filled(15, 'word').join(' ')}',
        '    ${List.filled(5, 'word').join(' ')}',
      ]);
      expect(coloured, [
        for (final line in plain) line.replaceFirst('+', terminal.green('+')),
      ]);
    });

    test('breaks running text of wide characters at 80 columns', () {
      final lines = style.wrapped(
        List.filled(30, '日本語').join(' '),
        first: '  ',
      );

      expect(lines.first, '  ${List.filled(11, '日本語').join(' ')}');
      expect(
        lines.map(ConsoleStyle.columnsOf),
        everyElement(lessThanOrEqualTo(80)),
      );
    });
  });

  group('a text that comes from what a project holds', () {
    const hostile = 'a\x1B[2Jb\nc\x1B[31md';
    const seen = r'a\x1B[2Jb\nc\x1B[31md';

    test('is shown in the title of a heading, which is as wide as what is '
        'seen of it', () {
      expect(
        style.heading('lib/$hostile.dart', '[1]', column: 41),
        '${'lib/$seen.dart'.padRight(41)}[1]',
      );
      expect(
        ConsoleStyle.terminal.heading(hostile, '[1]', column: 4),
        '\x1B[1m$seen\x1B[0m  [1]',
      );
    });

    test('is shown in running text, and starts no line of its own', () {
      expect(style.wrapped('The file $hostile is new.', first: '  '), [
        '  The file $seen is new.',
      ]);
    });

    test('is shown in the file and the key of a configuration error, and '
        'in its message', () {
      expect(
        style.configurationErrors([
          (file: 'o$hostile.yaml', key: 'assay.$hostile', message: hostile),
        ]),
        'Configuration errors  [1]\n'
        '  x o$seen.yaml: assay.$seen\n'
        '    $seen',
      );
    });

    test('never passes for an escape code of a style: those are the '
        'codes each form for a terminal draws with, and no other', () {
      const terminal = ConsoleStyle.terminal;
      final drawn = [
        terminal.bold('x'),
        terminal.dim('x'),
        terminal.red('x'),
        terminal.green('x'),
        terminal.yellow('x'),
        terminal.chip('x'),
      ].join();

      expect(drawn.replaceAll(ConsoleStyle.ownCodes, ''), 'xxxxx[x]');
      for (final other in [
        '\x1B[2J',
        '\x1B[5m',
        '\x1B[8m',
        '\x1B[31;5m',
        '\x1B]0;t\x07',
        '\x1B[m',
      ]) {
        expect(ConsoleStyle.ownCodes.hasMatch(other), isFalse, reason: other);
      }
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
          style.through,
          style.noLine,
        ],
        ['x', 'ok', '!', '->', ' * ', 'x', '+', '-', '!=', '-', '-'],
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
            style.through,
            style.noLine,
          ],
          ['✗', '✓', '!', '→', ' · ', '×', '●', '○', '≠', '–', '—'],
        );
      }
    });
  });
}
