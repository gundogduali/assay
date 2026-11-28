import 'package:assay_cli/assay_cli.dart';
import 'package:test/test.dart';

import '../support/console_text.dart';

/// The lines of [box] drawn 40 columns wide in [style].
List<String> _drawn(
  ConsoleBox box, {
  ConsoleStyle style = ConsoleStyle.terminalWithoutColour,
}) => box.linesIn(style, 40);

/// The lines of [spans] set in [width] columns.
List<String> _set(List<Span> spans, int width, {int hanging = 0}) =>
    setIn(spans, width, hanging: hanging);

/// The columns each of [lines] takes on a terminal.
Iterable<int> _widths(List<String> lines) => lines.map(ConsoleStyle.columnsOf);

void main() {
  group('the width of a page', () {
    test('is 100 columns where standard output is no terminal', () {
      expect(ConsolePage.widthFor(null), 100);
      expect(const ConsolePage(ConsoleStyle.plain).width, 100);
      expect(
        ConsolePage.of(ConsoleStyle.plain, terminalColumns: null).width,
        100,
      );
    });

    test('is the width of the terminal, kept between 60 and 120 '
        'columns', () {
      expect(ConsolePage.widthFor(80), 80);
      expect(ConsolePage.widthFor(40), 60);
      expect(ConsolePage.widthFor(60), 60);
      expect(ConsolePage.widthFor(120), 120);
      expect(ConsolePage.widthFor(300), 120);
      expect(
        ConsolePage.of(ConsoleStyle.terminal, terminalColumns: 90).width,
        90,
      );
    });

    test('draws boxes with one empty line between each two, and the lines '
        'below them after the last', () {
      const page = ConsolePage(ConsoleStyle.plain, width: 12);
      const box = ConsoleBox('A', [BoxGap()]);

      expect(page.drawn([box, box], below: ['below']), '''
+- A ------+
|          |
+----------+

+- A ------+
|          |
+----------+
below
''');
    });
  });

  group('a box', () {
    const box = ConsoleBox('Title', [
      BoxText([Span('a row')]),
    ], right: '3 in 2 files');

    test('has its title at the left of its top line and the text on the '
        'right at its right, and a space inside each side of a row', () {
      expect(_drawn(box), [
        '╭─ Title ─────────────── 3 in 2 files ─╮',
        '│ a row                                │',
        '╰──────────────────────────────────────╯',
      ]);
    });

    test('is drawn with +, - and | in the plain form', () {
      expect(_drawn(box, style: ConsoleStyle.plain), [
        '+- Title --------------- 3 in 2 files -+',
        '| a row                                |',
        '+--------------------------------------+',
      ]);
    });

    test('has a top line of its frame alone where it has no text on the '
        'right', () {
      expect(_drawn(const ConsoleBox('Title', [BoxGap()])), [
        '╭─ Title ──────────────────────────────╮',
        '│                                      │',
        '╰──────────────────────────────────────╯',
      ]);
    });

    test('moves a text on the right that does not fit beside the title '
        'into its first row, and a title that does not fit in the top '
        'line into its rows', () {
      expect(
        _drawn(
          const ConsoleBox('A title of thirty columns long', [
            BoxText([Span('a row')]),
          ], right: '6 groups'),
        ),
        [
          '╭─ A title of thirty columns long ─────╮',
          '│                             6 groups │',
          '│ a row                                │',
          '╰──────────────────────────────────────╯',
        ],
      );
      expect(
        _drawn(
          const ConsoleBox('A title that is far too long for the top line', [
            BoxText([Span('a row')]),
          ]),
        ),
        [
          '╭──────────────────────────────────────╮',
          '│ A title that is far too long for the │',
          '│ top line                             │',
          '│ a row                                │',
          '╰──────────────────────────────────────╯',
        ],
      );
    });

    test('has its title as its one row where it has no rows of its own, '
        'so that it is never an empty frame', () {
      expect(
        const ConsoleBox(
          'ok 1 file changed.',
          [],
        ).linesIn(ConsoleStyle.plain, 30),
        [
          '+----------------------------+',
          '| ok 1 file changed.         |',
          '+----------------------------+',
        ],
      );
      final done = const ConsoleBox(
        '✓ Done',
        [],
      ).linesIn(ConsoleStyle.terminal, 30).join('\n');
      expect(titlesIn(done), ['✓ Done']);
      expect(rowsOfBox(done, '✓ Done'), isEmpty);
    });

    test('colours its frame as secondary text and its title bold, a box of '
        'what is in order green, one of what fails red and one of what '
        'makes nothing fail yellow', () {
      const terminal = ConsoleStyle.terminal;
      String top(BoxTone tone) => ConsoleBox('T', const [
        BoxGap(),
      ], tone: tone).linesIn(terminal, 10).first;

      expect(
        top(BoxTone.plain),
        '${terminal.dim('╭─')} ${terminal.bold('T')} '
        '${terminal.dim('────╮')}',
      );
      expect(
        top(BoxTone.inOrder),
        '${terminal.green('╭─')} ${terminal.bold(terminal.green('T'))} '
        '${terminal.green('────╮')}',
      );
      expect(
        top(BoxTone.failing),
        '${terminal.red('╭─')} ${terminal.bold(terminal.red('T'))} '
        '${terminal.red('────╮')}',
      );
      expect(
        top(BoxTone.notice),
        '${terminal.yellow('╭─')} ${terminal.bold(terminal.yellow('T'))} '
        '${terminal.yellow('────╮')}',
      );
    });

    test('pads each row to its width by the columns a terminal gives its '
        'characters, whatever colours or widens them', () {
      const terminal = ConsoleStyle.terminal;
      final lines = ConsoleBox('日本', [
        BoxText([Span('red', paint: terminal.red), const Span('日本語')]),
      ], right: '😀').linesIn(terminal, 30);

      expect(_widths(lines), everyElement(30));
    });
  });

  group('the text of a box', () {
    test('breaks between words, and starts its later lines as far in as '
        'it is told', () {
      expect(_set([Span(List.filled(6, 'word').join(' '))], 15, hanging: 2), [
        'word word word',
        '  word word',
        '  word',
      ]);
    });

    test('keeps what stands between two backticks on one line where it '
        'fits on one, and breaks it between its words where it does '
        'not', () {
      expect(_set(const [Span('run `assay check --fix` now')], 22), [
        'run',
        '`assay check --fix`',
        'now',
      ]);
      expect(_set(const [Span('`assay check --scope changed`')], 14), [
        '`assay check',
        '--scope',
        'changed`',
      ]);
    });

    test('breaks a path that fits on no line after a slash, and a word '
        'without one at the last column', () {
      expect(
        _set(const [Span('see lib/features/checkout/order_card.dart')], 20),
        ['see lib/features/', 'checkout/', 'order_card.dart'],
      );
      expect(_set(const [Span('abcdefghijklmnopqrstuvwxyz')], 10), [
        'abcdefghij',
        'klmnopqrst',
        'uvwxyz',
      ]);
    });

    test('counts a wide character as two columns', () {
      expect(_set(const [Span('日本語日本語')], 7), ['日本語', '日本語']);
    });

    test('shows what comes from a project in a form that is seen, which '
        'starts no line of its own', () {
      expect(_set(const [Span('a\x1B[2J\nb')], 40), [r'a\x1B[2J\nb']);
    });

    test('paints each run of words in one paint as one, and the spaces '
        'between two runs not at all', () {
      const terminal = ConsoleStyle.terminal;

      expect(
        _set([
          Span('one two', paint: terminal.dim),
          Span('three', paint: terminal.red, gap: 2),
        ], 40),
        ['${terminal.dim('one two')}  ${terminal.red('three')}'],
      );
    });

    test('is one empty line where there is none', () {
      expect(_set(const [], 10), ['']);
    });

    test('keeps the spaces of a verbatim piece, as of a line of code, and '
        'breaks it only where it fits on no line', () {
      expect(
        _set(const [
          Span.verbatim('- 9 |'),
          Span.verbatim('    if (a  &&  b) {'),
        ], 40),
        ['- 9 |     if (a  &&  b) {'],
      );
      expect(_set(const [Span.verbatim('  return  first + second;')], 16), [
        '  return  first',
        '+ second;',
      ]);
      expect(_set(const [Span('a'), Span.verbatim('')], 10), ['a']);
    });
  });

  group('a table', () {
    const table = ConsoleTable(
      [
        TableColumn(''),
        TableColumn('Name'),
        TableColumn.right('Count'),
        TableColumn('Note', flexible: true),
      ],
      [
        TextRow([Span('lib/a.dart')]),
        CellRow([Span('x'), Span('first'), Span('1'), Span('one note')]),
        CellRow([Span('x'), Span('second'), Span('12')]),
        TextRow([Span('a text below the row, which is long')], under: 1),
        GapRow(),
        CellRow([Span('!'), Span('third'), Span('123')]),
      ],
    );

    test('has a header row of the names of its columns and a rule from the '
        'first named one, sets numbers on the right, and gives the '
        'flexible column the width left', () {
      expect(table.linesIn(ConsoleStyle.terminalWithoutColour, 36), [
        '   Name    Count  Note',
        '   ─────────────────────────────────',
        'lib/a.dart',
        'x  first       1  one note',
        'x  second     12',
        '   a text below the row, which is',
        '   long',
        '',
        '!  third     123',
      ]);
    });

    test('breaks a cell inside its column, and never takes more than its '
        'width', () {
      final lines = const ConsoleTable(
        [TableColumn('File', flexible: true), TableColumn.right('Lines')],
        [
          CellRow([
            Span('lib/presentation/item_detail/view/item_detail_context.dart'),
            Span('60–98'),
          ]),
        ],
      ).linesIn(ConsoleStyle.plain, 31);

      expect(lines, [
        'File                      Lines',
        '-------------------------------',
        'lib/presentation/         60–98',
        'item_detail/view/',
        'item_detail_context.dart',
      ]);
      expect(_widths(lines), everyElement(lessThanOrEqualTo(31)));
    });

    test('breaks a path after a slash before it breaks a word, where that '
        'makes the table fit, and keeps the path whole where a word breaks '
        'anyway', () {
      List<String> linesOf(String name, int width) => ConsoleTable(
        const [TableColumn('File'), TableColumn('Name')],
        [
          CellRow([const Span('lib/over_limits.dart'), Span(name)]),
        ],
      ).linesIn(ConsoleStyle.plain, width);

      expect(linesOf('suppressedParameters', 38), [
        'File              Name',
        '-' * 38,
        'lib/              suppressedParameters',
        'over_limits.dart',
      ]);
      expect(linesOf('ARatherLongClassNameThatTakesUpTheWidth.aMethod', 46), [
        'File                  Name',
        '-' * 46,
        'lib/over_limits.dart  ARatherLongClassNameThat',
        '                      TakesUpTheWidth.aMethod',
      ]);
    });

    test('leaves out a column with no name and no text, and has no header '
        'row where no column has a name', () {
      expect(
        const ConsoleTable(
          [TableColumn(''), TableColumn(''), TableColumn('')],
          [
            CellRow([Span('Preset'), Span(''), Span('strict')]),
            CellRow([Span('Files'), Span(''), Span('42')]),
          ],
        ).linesIn(ConsoleStyle.plain, 40),
        ['Preset  strict', 'Files   42'],
      );
    });

    test('breaks a text between its words before it breaks a word, and a '
        'name of a column inside its column where the columns are narrower '
        'than their names', () {
      final lines = const ConsoleTable(
        [
          TableColumn('Metric'),
          TableColumn.right('Over limit'),
          TableColumn('Name'),
        ],
        [
          CellRow([
            Span('cyclomatic complexity'),
            Span('2'),
            Span('ARatherLongName'),
          ]),
        ],
      ).linesIn(ConsoleStyle.plain, 30);

      expect(lines, [
        'Metric       Over  Name',
        '            limit',
        '------------------------------',
        'cyclomatic      2  ARatherLong',
        'complexity         Name',
      ]);
    });

    test('starts a row of text before its column, and never before the left '
        'of the box, by a negative indent', () {
      expect(
        const ConsoleTable(
          [TableColumn('Key'), TableColumn('Value')],
          [
            TextRow([Span('a check')], indent: -2),
            CellRow([Span('max'), Span('60')]),
            TextRow([Span('far out')], indent: -9),
          ],
          indent: 2,
        ).linesIn(ConsoleStyle.plain, 20),
        ['  Key  Value', '  ----------', 'a check', '  max  60', 'far out'],
      );
    });

    test('says how wide it is where none of its cells is broken: its '
        'columns that take any width, two apart, and its indent', () {
      expect(table.naturalWidth, 1 + 2 + 6 + 2 + 5 + 2 + 8);
      expect(
        const ConsoleTable(
          [TableColumn(''), TableColumn('A'), TableColumn('')],
          [
            CellRow([Span(''), Span('abc')]),
          ],
          indent: 2,
        ).naturalWidth,
        5,
      );
    });

    test('colours its header row and its rule as secondary text', () {
      const terminal = ConsoleStyle.terminal;

      expect(
        const ConsoleTable(
          [TableColumn('A')],
          [
            CellRow([Span('a')]),
          ],
        ).linesIn(terminal, 10).take(2),
        [terminal.dim('A'), terminal.dim('─')],
      );
    });
  });
}
