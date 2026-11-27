/// What the tests of the text written for a person ask of it.
library;

import 'package:assay_cli/assay_cli.dart';
import 'package:test/test.dart';

/// [text] without the escape codes that colour it.
String withoutColour(String text) =>
    text.replaceAll(RegExp('\x1B\\[[0-9;]*m'), '');

/// The characters of [text] that are not ASCII, each once.
Set<String> nonAsciiIn(String text) => {
  for (final rune in text.runes)
    if (rune > 0x7E || (rune < 0x20 && rune != 0x0A)) String.fromCharCode(rune),
};

/// The number of characters of the longest line of [text].
int widestLine(String text) => text
    .split('\n')
    .map((line) => line.runes.length)
    .fold(0, (widest, width) => width > widest ? width : widest);

/// [text] with every run of spaces and line breaks made one space: what a
/// message says, wherever its lines were broken.
String unbroken(String text) => text.replaceAll(RegExp(r'\s+'), ' ');

/// The boxes of [text], a console report, in their order: each by its
/// title, with its rows between the frame, without the frame and the
/// space inside it, and without the spaces at their ends. A box whose top
/// line holds no title, as a box with no rows of its own, is titled by its
/// first row. The colour of [text] is taken out first.
List<({String title, String? right, List<String> rows})> boxesIn(String text) {
  final boxes = <({String title, String? right, List<String> rows})>[];
  List<String>? rows;
  var titleInRows = false;
  for (final line in withoutColour(text).split('\n')) {
    final top = rows == null ? _topOf(line) : null;
    if (top != null) {
      rows = [];
      boxes.add((title: top.title ?? '', right: top.right, rows: rows));
      titleInRows = top.title == null;
    } else if (rows != null && RegExp(r'^[╰+][─-]+[╯+]$').hasMatch(line)) {
      rows = null;
    } else if (rows != null && RegExp('^[│|] ').hasMatch(line)) {
      final row = line.substring(2, line.length - 2).trimRight();
      if (titleInRows) {
        boxes.last = (title: row, right: null, rows: rows);
        titleInRows = false;
      } else {
        rows.add(row);
      }
    }
  }
  return boxes;
}

/// What the top line [line] of a box says: its title and its text on the
/// right, with no title where the line is only the frame; `null` where
/// [line] is no top line.
({String? title, String? right})? _topOf(String line) {
  final top = RegExp(
    r'^[╭+][─-] (.*?) [─-]+(?: (.*) [─-])?[╮+]$',
  ).firstMatch(line);
  if (top != null) return (title: top[1] ?? '', right: top[2]);
  return RegExp(r'^[╭+][─-]+[╮+]$').hasMatch(line)
      ? (title: null, right: null)
      : null;
}

/// The rows of the box of [text] whose title is [title].
List<String> rowsOfBox(String text, String title) => boxesIn(text)
    .firstWhere(
      (box) => box.title == title,
      orElse: () => throw StateError('No box is titled `$title` in:\n$text'),
    )
    .rows;

/// The titles of the boxes of [text], in their order.
List<String> titlesIn(String text) => [
  for (final box in boxesIn(text)) box.title,
];

/// [text], a console report, with its boxes taken apart: each row without
/// the frame on its sides, and no line of a frame, so that a sentence that
/// a box broke over its rows reads on once [unbroken] joins them. The
/// colour of [text] is taken out first.
String unframed(String text) => [
  for (final line in withoutColour(text).split('\n'))
    if (RegExp(r'^[│|] .* [│|]$').hasMatch(line))
      line.substring(2, line.length - 2)
    else if (!RegExp('^[╭╰+][─-]').hasMatch(line))
      line,
].join('\n');

/// Expects every line of a box of [text] to take [width] columns on a
/// terminal, as its frame does, and no other line of it to take more.
void expectBoxesOfWidth(String text, int width) {
  final lines = text.split('\n');
  final inBoxes = [
    for (final line in lines)
      if (RegExp('^(\x1B\\[[0-9]+m)*[╭│╰+|]').hasMatch(line)) line,
  ];
  expect(inBoxes, isNotEmpty);
  expect(inBoxes.map(ConsoleStyle.columnsOf), everyElement(width));
  expect(
    lines.map(ConsoleStyle.columnsOf),
    everyElement(lessThanOrEqualTo(width)),
  );
}

/// The forms of a text for a person to read, each by the options of a
/// command that ask for it on a terminal, with whether the person asked
/// every program for no colour: the form for a terminal, the one without
/// colour and the plain form.
const List<({String name, String colour, bool noColour})> formsOnATerminal = [
  (name: 'terminal', colour: 'always', noColour: false),
  (name: 'terminalWithoutColour', colour: 'auto', noColour: true),
  (name: 'plain', colour: 'never', noColour: false),
];
