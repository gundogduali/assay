/// Text as the Markdown reporter writes it: every name, path and message
/// that comes from a project, in a cell of a table, in a line of text and
/// as code, as GitHub's Markdown reads it.
///
/// A message, a path or a rule can carry any character, and Markdown gives
/// a meaning to many of them: a pipe ends a cell of a table, a backtick
/// opens code, `<` opens markup, `*`, `_` and `~` emphasis, `[` a link and
/// `$` mathematics. GitHub besides turns `@name` into a mention, which
/// notifies the person of that name where the text is a comment, and `#12`,
/// `GH-12` and the address of an issue, a pull request or a discussion
/// into a reference to it, which the item referred to shows. None of them
/// may do so in a report: each is written so that GitHub shows it as the
/// character it is, and no address of such an item is a link.
library;

import 'package:assay_cli/src/printable.dart';

/// The most characters a Markdown report holds: GitHub takes a comment of
/// 65,536 characters at most, and a report goes into one.
const markdownMost = 60000;

/// The most characters of one text of a project that a report writes: a
/// longer one is cut, and ends with an ellipsis.
const _mostOfAText = 500;

/// The characters that open or close markup in a line of Markdown, or end
/// a cell of a table, and that a backslash makes plain: GitHub's Markdown
/// takes a backslash before any punctuation of ASCII for the character
/// itself.
const _escaped = r'\`*[<&|~$';

/// The characters after which GitHub reads a name as a mention or a
/// number as a reference to an issue. A zero-width space after each keeps
/// it from doing so and is not seen.
const _referring = '@#';

/// The character reference of the zero-width space.
const _zeroWidthSpace = '&#8203;';

/// The references to an issue that GitHub reads besides `#12`, each up to
/// the character after which a zero-width space keeps it from being one:
/// `GH-12`, in letters of either case, to its hyphen; and the address of
/// an issue, a pull request or a discussion, to the colon after its scheme
/// or to the `www` it starts with, so that it is no link.
final RegExp _otherReferences = RegExp(
  r'\bgh-(?=[0-9])|'
  r'\b(?:https?:|www)(?=(?://|\.)\S*/(?:issues|pull|discussions)/[0-9])',
  caseSensitive: false,
);

/// A letter or a digit of ASCII.
final RegExp _letterOrDigit = RegExp('[A-Za-z0-9]');

/// What makes a line of Markdown a quote, an item of a list or the line
/// below a heading when it starts with it: one of these characters, or a
/// number with a point or a parenthesis after it.
final RegExp _startsABlock = RegExp(r'^(?:[>+=-]|\d+[.)])');

/// [text], which comes from a project, as a report writes it in a cell of
/// a table or in a line: on one line, every character a terminal acts on
/// in the form [printable] gives it, cut after [_mostOfAText] characters,
/// and every character that Markdown or GitHub gives a meaning to written
/// so that it is shown as it is.
///
/// An underscore between two letters or digits, as in `avoid_dynamic`,
/// stays as it is: there it neither opens nor closes emphasis.
String markdownText(String text) {
  final shown = _cut(printable(text));
  final breaks = {
    for (final reference in _otherReferences.allMatches(shown))
      reference.end - 1,
  };
  final written = StringBuffer();
  for (var index = 0; index < shown.length; index++) {
    final character = shown[index];
    if (_escaped.contains(character) ||
        (character == '_' && !_isInsideAWord(shown, index))) {
      written.write('\\$character');
    } else {
      written.write(character);
    }
    if (_referring.contains(character) || breaks.contains(index)) {
      written.write(_zeroWidthSpace);
    }
  }
  return '$written';
}

/// [text] as a report writes it at the start of a line, as an item of a
/// list: as [markdownText] writes it, with a backslash before what would
/// make the line a quote, an item of a list of its own or the line below a
/// heading.
String markdownLine(String text) {
  final written = markdownText(text.trimLeft());
  final start = _startsABlock.firstMatch(written);
  if (start == null) return written;
  final end = start.end - 1;
  return '${written.substring(0, end)}\\${written.substring(end)}';
}

/// [text] as code in a line, not in a table: between more backticks than
/// any run of backticks of its own, with a space inside each end where it
/// starts or ends with a backtick or a space, which Markdown takes off
/// again. Each character a terminal acts on is in the form [printable]
/// gives it; inside code nothing else has a meaning.
String markdownCode(String text) {
  final shown = printable(text);
  final longest = RegExp('`+')
      .allMatches(shown)
      .map((run) => run.end - run.start)
      .fold(0, (longest, length) => length > longest ? length : longest);
  final fence = '`' * (longest + 1);
  final padded = RegExp(r'^[` ]|[` ]$').hasMatch(shown) ? ' $shown ' : shown;
  return '$fence$padded$fence';
}

/// A table of [heading] and [rows], each row of as many cells as the
/// heading, and each cell a text that [markdownText] wrote or that holds no
/// markup. The columns of [alignedRight] are set to the right, as numbers
/// are, and the others to the left.
String markdownTable(
  List<String> heading,
  Iterable<List<String>> rows, {
  Set<int> alignedRight = const {},
}) {
  final delimiters = [
    for (final (column, _) in heading.indexed)
      if (alignedRight.contains(column)) '--:' else ':--',
  ];
  return [
    markdownRow(heading),
    '|${delimiters.join('|')}|',
    for (final cells in rows) markdownRow(cells),
  ].join('\n');
}

/// The line of a row of a table with [cells].
String markdownRow(Iterable<String> cells) => '| ${cells.join(' | ')} |';

/// The block of the list [items] that a report shows the first ten of:
/// [title] with the count of all of them, a table of [heading] with the
/// cells [cellsOf] gives each of the first ten, and below it how many more
/// there are; `null` where there is none.
String? markdownList<T>(
  String title,
  List<T> items, {
  required List<String> heading,
  required List<String> Function(T item) cellsOf,
}) {
  if (items.isEmpty) return null;
  final more = items.length - _firstOfAList;
  return [
    '### $title (${items.length})',
    '',
    markdownTable(heading, items.take(_firstOfAList).map(cellsOf)),
    if (more > 0) ...['', '+$more more.'],
  ].join('\n');
}

/// How many items of a list a report shows.
const _firstOfAList = 10;

/// [document] with no more than [markdownMost] characters: where it is
/// longer, cut at the end of the last line that fits, with a line that
/// says so.
String markdownCapped(String document) {
  if (document.length <= markdownMost) return document;
  const cut =
      '\n\nThe report is cut here: it would be longer than $markdownMost '
      'characters.\n';
  final end = document.lastIndexOf('\n', markdownMost - cut.length);
  return '${document.substring(0, end < 0 ? 0 : end)}$cut';
}

/// Whether the underscore at [index] of [text] stands between two letters
/// or digits of ASCII.
bool _isInsideAWord(String text, int index) =>
    index > 0 &&
    index < text.length - 1 &&
    _letterOrDigit.hasMatch(text[index - 1]) &&
    _letterOrDigit.hasMatch(text[index + 1]);

/// [text] cut after [_mostOfAText] characters, with an ellipsis, and never
/// between the two halves of a character outside the first plane.
String _cut(String text) {
  if (text.length <= _mostOfAText) return text;
  const end = _mostOfAText - 1;
  final last = text.codeUnitAt(end - 1);
  final whole = last >= _firstHalves && last < _secondHalves ? end - 1 : end;
  return '${text.substring(0, whole)}…';
}

/// Where the first and the second halves of the characters outside the
/// first plane start among the code units of a string.
const _firstHalves = 0xD800;
const _secondHalves = 0xDC00;
