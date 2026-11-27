import 'package:assay_cli/assay_cli.dart';
import 'package:test/test.dart';

void main() {
  const style = ConsoleStyle.plain;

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
  });

  group('a text that comes from what a project holds', () {
    test('never passes for an escape code of a style: those are the '
        'codes each form for a terminal draws with, and no other', () {
      const terminal = ConsoleStyle.terminal;
      final drawn = [
        terminal.bold('x'),
        terminal.dim('x'),
        terminal.red('x'),
        terminal.green('x'),
        terminal.yellow('x'),
      ].join();

      expect(drawn.replaceAll(ConsoleStyle.ownCodes, ''), 'xxxxx');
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
