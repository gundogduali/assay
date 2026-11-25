/// How GitHub reads a document of its Markdown, for the tests of the
/// Markdown reporter: the tables of a document and their cells, split as
/// the specification of GitHub's Markdown splits a row, and the text a
/// cell shows, read as the specification reads the escapes of a line.
library;

import 'package:test/test.dart';

/// The tables of [document], each its rows, the heading first and without
/// the line of the delimiters, each row its cells. A table is a line of
/// cells followed by a line of delimiters, and every line of cells after
/// them up to one that is not a row.
List<List<List<String>>> tablesOf(String document) {
  final lines = document.split('\n');
  final tables = <List<List<String>>>[];
  var index = 0;
  while (index + 1 < lines.length) {
    if (!lines[index].startsWith('|') ||
        !_delimiters.hasMatch(lines[index + 1])) {
      index++;
      continue;
    }
    final table = [cellsOf(lines[index])];
    index += 2;
    while (index < lines.length && lines[index].startsWith('|')) {
      table.add(cellsOf(lines[index++]));
    }
    tables.add(table);
  }
  return tables;
}

/// A line of the delimiters of a table, each column aligned or not.
final RegExp _delimiters = RegExp(r'^\|(?: *:?-+:? *\|)+$');

/// The cells of [row], a line of a table, as GitHub splits it: at each
/// pipe that no backslash escapes, where a backslash escapes the character
/// after it whatever that is; the pipes at the start and at the end open
/// and close the row, and each cell is without the spaces around it.
List<String> cellsOf(String row) {
  final cells = <String>[];
  final cell = StringBuffer();
  for (var index = 0; index < row.length; index++) {
    final character = row[index];
    if (character == r'\' && index + 1 < row.length) {
      cell
        ..write(character)
        ..write(row[++index]);
    } else if (character == '|') {
      cells.add('$cell'.trim());
      cell.clear();
    } else {
      cell.write(character);
    }
  }
  if ('$cell'.trim().isNotEmpty) cells.add('$cell'.trim());
  return cells.first.isEmpty ? cells.sublist(1) : cells;
}

/// The characters that open or close markup in a line of GitHub's
/// Markdown, or that it reads as the start of a mention, of a reference to
/// an issue or of mathematics. A backslash before a punctuation character
/// of ASCII makes it the character itself.
const _markup = r'\`*_[<&~$|@#';

/// The character reference of the zero-width space, which keeps an `@` and
/// a `#` before it from starting a mention or a reference, and a reference
/// to an issue of another form from being one.
const _zeroWidthSpace = '&#8203;';

/// The text GitHub shows of [text], a cell or a line that a reporter wrote
/// as plain text: each backslash escape as the character it escapes, and
/// the reference of the zero-width space as nothing, after an `@` or a `#`
/// and wherever else it stands.
///
/// Fails the test where [text] holds markup: a character of [_markup] that
/// nothing escapes. An underscore between two letters or digits is none,
/// as it neither opens nor closes emphasis there.
String shownText(String text) {
  final shown = StringBuffer();
  for (var index = 0; index < text.length; index++) {
    final character = text[index];
    if (character == r'\' && index + 1 < text.length) {
      shown.write(text[++index]);
    } else if ('@#'.contains(character) &&
        text.startsWith(_zeroWidthSpace, index + 1)) {
      shown.write(character);
      index += _zeroWidthSpace.length;
    } else if (text.startsWith(_zeroWidthSpace, index)) {
      index += _zeroWidthSpace.length - 1;
    } else if (character == '_' && _isInsideAWord(text, index)) {
      shown.write(character);
    } else if (_markup.contains(character)) {
      fail('`$character` at $index of `$text` is markup.');
    } else {
      shown.write(character);
    }
  }
  return '$shown';
}

bool _isInsideAWord(String text, int index) =>
    index > 0 &&
    index < text.length - 1 &&
    RegExp('[A-Za-z0-9]').hasMatch(text[index - 1]) &&
    RegExp('[A-Za-z0-9]').hasMatch(text[index + 1]);
