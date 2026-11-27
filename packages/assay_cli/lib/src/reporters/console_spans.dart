/// Text set in a given number of columns, as a box of the console report
/// holds it: broken between words, a path after a slash, and a word that
/// is longer than a whole line where it has to be.
library;

import 'dart:math';

import 'package:assay_cli/src/reporters/console_style.dart';

/// What paints a text: a colour of the style, or bold, or secondary text.
typedef Paint = String Function(String text);

/// A piece of text in one paint, which a line may break inside.
///
/// Its [text] may come from what a project holds: it is [ConsoleStyle.shown]
/// when it is set, so it brings no character a terminal acts on and no line
/// of its own.
final class Span {
  /// Creates the piece [text], painted with [paint] where it is given,
  /// [gap] spaces after the piece before it on the same line.
  const Span(this.text, {this.paint, this.gap = 1}) : keepsSpaces = false;

  /// Creates the piece [text] that keeps its spaces, as a line of code
  /// does: it is set as one word, which a line breaks inside only where it
  /// fits on no line, and an empty [text] is nothing.
  const Span.verbatim(this.text, {this.paint, this.gap = 1})
    : keepsSpaces = true;

  /// The text, as it comes.
  final String text;

  /// What paints the words of the text, or `null` for none.
  final Paint? paint;

  /// How many spaces stand between the piece and the one before it, where
  /// both are on one line.
  final int gap;

  /// Whether the spaces of [text] are kept, so that it is one word.
  final bool keepsSpaces;
}

/// The lines that [spans] make, set in [width] columns, counted as
/// [ConsoleStyle.columnsOf] counts them: none is wider.
///
/// A line breaks between words. What stands between two backticks, such
/// as a command, is kept on one line as long as it fits on one. A word
/// that fits on no line, such as a long path, breaks after a slash, and
/// where it has none that comes early enough, at the last column. Every
/// line after the first starts with [hanging] spaces. There is always one
/// line, which is empty for no text.
List<String> setIn(List<Span> spans, int width, {int hanging = 0}) {
  final setter = _Setter(width, hanging);
  _wordsOf(spans).forEach(setter.add);
  return setter.finish();
}

/// The parts of [text] that a line is not broken in: its words, and what
/// stands between two backticks with the words that touch it.
List<String> unbreakableWords(String text) {
  final parts = <String>[];
  var inCode = false;
  for (final word in text.split(' ').where((word) => word.isNotEmpty)) {
    if (inCode) {
      parts.last = '${parts.last} $word';
    } else {
      parts.add(word);
    }
    if ('`'.allMatches(word).length.isOdd) inCode = !inCode;
  }
  return parts;
}

/// [text], set to [width] columns on the side [toTheRight] says: the
/// spaces that fill the width before it or after it.
String padded(String text, int width, {bool toTheRight = false}) {
  final fill = ' ' * max(0, width - ConsoleStyle.columnsOf(text));
  return toTheRight ? '$fill$text' : '$text$fill';
}

/// One word of a text to set, with its paint and the spaces before it.
final class _Word {
  const _Word(this.text, this.paint, this.gap);

  final String text;
  final Paint? paint;
  final int gap;

  int get columns => ConsoleStyle.columnsOf(text);
}

List<_Word> _wordsOf(List<Span> spans) => [
  for (final span in spans)
    if (!span.keepsSpaces)
      for (final (index, word) in unbreakableWords(
        ConsoleStyle.shown(span.text),
      ).indexed)
        _Word(word, span.paint, index == 0 ? span.gap : 1)
    else if (span.text.isNotEmpty)
      _Word(ConsoleStyle.shown(span.text), span.paint, span.gap),
];

/// The lines of a text while they are set.
final class _Setter {
  _Setter(this.width, this.hanging);

  final int width;
  final int hanging;
  final _lines = <String>[];
  var _line = <_Word>[];

  /// The spaces the line starts with.
  var _indent = 0;

  /// The columns the line takes so far, with its indent.
  var _taken = 0;

  void add(_Word word) {
    if (_fits(word)) return _append(word);
    // A word that fits on no line goes on where the line has room for a
    // piece of it up to a slash or a space.
    final fitsNoLine = hanging + word.columns > width;
    if (_line.isNotEmpty && !(fitsNoLine && _hasRoomForAPiece(word))) _end();
    if (_fits(word)) return _append(word);
    _breakUp(word);
  }

  bool _hasRoomForAPiece(_Word word) =>
      _softCutOf(word.text, width - _taken - word.gap) > 0;

  List<String> finish() {
    if (_line.isNotEmpty || _lines.isEmpty) _end();
    return _lines;
  }

  bool _fits(_Word word) =>
      _taken + (_line.isEmpty ? 0 : word.gap) + word.columns <= width;

  void _append(_Word word) {
    _taken += (_line.isEmpty ? 0 : word.gap) + word.columns;
    _line.add(word);
  }

  void _end() {
    _lines.add(_rendered(_line, _indent));
    _line = [];
    _indent = hanging;
    _taken = hanging;
  }

  /// Sets [word], which fits on no line, in pieces: each but the last on a
  /// line of its own, and the last on the line that the next word follows.
  void _breakUp(_Word word) {
    var rest = word.text;
    var gap = _line.isEmpty ? 0 : word.gap;
    while (true) {
      final room = max(1, width - _taken - gap);
      if (ConsoleStyle.columnsOf(rest) <= room) {
        return _append(_Word(rest, word.paint, gap));
      }
      final cut = _cutOf(rest, room);
      _append(_Word(rest.substring(0, cut).trimRight(), word.paint, gap));
      _end();
      rest = rest.substring(cut).trimLeft();
      gap = 0;
    }
  }
}

/// Where [text], which is wider than [room] columns, is cut: before the
/// last space, or where it has none after the last slash, that leaves the
/// first piece no wider than [room], and else after the last character
/// that does. The first piece holds one character at least.
int _cutOf(String text, int room) {
  final soft = _softCutOf(text, room);
  if (soft > 0) return soft;
  final hard = _cuts(text, room).lastOrNull?.$1 ?? 0;
  return hard > 0 ? hard : String.fromCharCode(text.runes.first).length;
}

/// Where [text] is cut so that the first piece is no wider than [room]
/// columns, as late as can be: before a space, as between the words of a
/// command between backticks, and where there is none, after a slash; 0
/// where it cannot be.
int _softCutOf(String text, int room) {
  var space = 0;
  var slash = 0;
  for (final (at, character) in _cuts(text, room)) {
    if (character == ' ' && at > 1) space = at - 1;
    if (character == '/') slash = at;
  }
  return space > 0 ? space : slash;
}

/// The places after each character of [text] while what stands before
/// them is no wider than [room] columns, each with that character.
Iterable<(int, String)> _cuts(String text, int room) sync* {
  var columns = 0;
  var offset = 0;
  for (final rune in text.runes) {
    final character = String.fromCharCode(rune);
    columns += ConsoleStyle.columnsOf(character);
    if (columns > room) return;
    offset += character.length;
    yield (offset, character);
  }
}

/// [words] as one line behind [indent] spaces, each run of words in one
/// paint painted as one.
String _rendered(List<_Word> words, int indent) {
  final line = StringBuffer(' ' * indent);
  var run = StringBuffer();
  Paint? paint;
  void flush() {
    final text = '$run';
    final painting = paint;
    line.write(painting == null || text.isEmpty ? text : painting(text));
    run = StringBuffer();
  }

  for (final (index, word) in words.indexed) {
    final gap = index == 0 ? '' : ' ' * word.gap;
    if (index > 0 && word.paint != paint) {
      flush();
      line.write(gap);
    } else {
      run.write(gap);
    }
    paint = word.paint;
    run.write(word.text);
  }
  flush();
  return '$line';
}
