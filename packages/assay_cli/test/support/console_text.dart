/// What the tests of the text written for a person ask of it.
library;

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
