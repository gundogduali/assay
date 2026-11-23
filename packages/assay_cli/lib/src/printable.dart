/// Text as the program prints it for a person to read: with nothing in it
/// that a terminal would act on.
///
/// The name of a file, a key of an options file, a message and whatever
/// else comes from what a project holds can carry control characters. A
/// terminal does not show them: it clears the screen for them, moves the
/// cursor, sets its title or writes over a line. Every such text passes
/// through [printable] on its way out, which writes each of them in a form
/// that is seen.
library;

/// The characters a terminal acts on and does not show: the control
/// characters below the space, the delete character, the control
/// characters of the second set, the line and the paragraph separator, and
/// the characters that set the direction of the text around them.
final RegExp _acting = RegExp(
  r'[\x00-\x1F\x7F-\x9F\u2028\u2029\u202A-\u202E\u2066-\u2069]',
);

/// Those of [_acting] that the escapes of a JSON text do not cover by
/// themselves: an encoder writes every control character below the space
/// as an escape, and the others as they are.
final RegExp _actingInJson = RegExp(
  r'[\x7F-\x9F\u2028\u2029\u202A-\u202E\u2066-\u2069]',
);

/// A line feed, and a carriage return that a line feed follows: how the
/// lines of a text end.
final RegExp _lineEnd = RegExp(r'\r?\n');

/// [text] with every character that a terminal would act on written in a
/// form that is seen: as Dart writes it in a string, `\x1B` for the escape
/// character, `\n` for a line feed, `\u202E` for a character above the
/// second set.
///
/// A text of one line stays one line: its line feeds are written out like
/// the rest, so that nothing in it starts a line of its own. With
/// [keepsLines] the ends of the lines stay as they are, for a text that is
/// made of lines. What [keeping] matches stays as it is as well: the
/// escape codes a style draws its own colours with.
String printable(String text, {bool keepsLines = false, Pattern? keeping}) {
  if (!_acting.hasMatch(text)) return text;
  if (keeping != null) {
    return text.splitMapJoin(
      keeping,
      onNonMatch: (rest) => printable(rest, keepsLines: keepsLines),
    );
  }
  if (keepsLines) {
    return text.splitMapJoin(_lineEnd, onNonMatch: printable);
  }
  return text.replaceAllMapped(_acting, (match) => _seen(match[0] ?? ''));
}

/// [json], a JSON text, with every character that a terminal would act on
/// written as the escape the format has for it, such as `\u009b`. The text
/// says the same to whatever reads it as JSON: such a character stands in
/// a string only, where the escape is another way of writing it. The line
/// feeds between the entries of an indented text stay.
String jsonWithEscapes(String json) => json.replaceAllMapped(
  _actingInJson,
  (match) => '\\u${_hexOf(match[0] ?? '', digits: _digitsOfAUnit)}',
);

/// The form in which [character], one of [_acting], is seen.
String _seen(String character) {
  const short = {'\n': r'\n', '\r': r'\r', '\t': r'\t'};
  final hex = _hexOf(character, digits: _digitsOfAByte).toUpperCase();
  return short[character] ??
      (hex.length == _digitsOfAByte
          ? '\\x$hex'
          : '\\u${hex.padLeft(_digitsOfAUnit, '0')}');
}

/// The code of [character] in hexadecimal digits, [digits] of them at the
/// least.
String _hexOf(String character, {required int digits}) =>
    character.codeUnitAt(0).toRadixString(_hexadecimal).padLeft(digits, '0');

const _hexadecimal = 16;

/// How many hexadecimal digits a byte has, and a code unit of a string.
const _digitsOfAByte = 2;
const _digitsOfAUnit = 4;
