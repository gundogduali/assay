/// Text as the agent plugin hands it over for an agent or a person to
/// read: with nothing in it that a terminal would act on.
///
/// The name of a file, a message and whatever else comes from what a
/// project holds can carry control characters. A terminal does not show
/// them: it clears the screen for them, moves the cursor, sets its title or
/// writes over a line. Every such text passes through [printable] on its
/// way out, which writes each of them in a form that is seen.
library;

/// The characters a terminal acts on and does not show: the control
/// characters below the space, the delete character, the control
/// characters of the second set, the line and the paragraph separator, and
/// the characters that set the direction of the text around them.
final RegExp _acting = RegExp(
  r'[\x00-\x1F\x7F-\x9F\u2028\u2029\u202A-\u202E\u2066-\u2069]',
);

/// [text] with every character that a terminal would act on written in a
/// form that is seen: as Dart writes it in a string, `\x1B` for the escape
/// character, `\n` for a line feed, `\u202E` for a character above the
/// second set.
///
/// A text of one line stays one line: its line feeds are written out like
/// the rest, so that nothing in it starts a line of its own.
String printable(String text) => _acting.hasMatch(text)
    ? text.replaceAllMapped(_acting, (match) => _seen(match[0] ?? ''))
    : text;

/// The form in which [character], one of [_acting], is seen.
String _seen(String character) {
  const short = {'\n': r'\n', '\r': r'\r', '\t': r'\t'};
  final hex = character
      .codeUnitAt(0)
      .toRadixString(_hexadecimal)
      .padLeft(_digitsOfAByte, '0')
      .toUpperCase();
  return short[character] ??
      (hex.length == _digitsOfAByte
          ? '\\x$hex'
          : '\\u${hex.padLeft(_digitsOfAUnit, '0')}');
}

const _hexadecimal = 16;

/// How many hexadecimal digits a byte has, and a code unit of a string.
const _digitsOfAByte = 2;
const _digitsOfAUnit = 4;
