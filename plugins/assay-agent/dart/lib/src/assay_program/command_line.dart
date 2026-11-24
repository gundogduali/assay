/// The words of [line], a command line as a person writes it in a
/// setting, split as a shell splits words, without a shell: nothing in it
/// is expanded, substituted or run.
///
/// Words are separated by white space. Text in single quotes is taken as it
/// stands, and text in double quotes as well but for a backslash before a
/// double quote or a backslash, which stands for that character. Outside
/// quotes a backslash stands for the character after it. On Windows, where
/// [windows] is set, a backslash is a separator of a path and stands for
/// itself, and only double quotes group. Quotes join what they hold to the
/// word they are in, and `''` or `""` alone is an empty word.
///
/// Throws a [FormatException] when a quote is not closed, or [line] holds
/// no word.
List<String> commandLineWords(String line, {required bool windows}) {
  final words = _Words(line, windows: windows);
  while (words.next()) {}
  return words.done();
}

/// The splitting of one command line into words, a character at a time.
final class _Words {
  _Words(this._line, {required bool windows}) : _windows = windows;

  final String _line;

  final bool _windows;

  final _words = <String>[];

  final _word = StringBuffer();

  /// Whether a word is under way, also an empty one in quotes.
  bool _inWord = false;

  /// The quote that is open, or `null`.
  String? _quote;

  int _at = 0;

  /// Takes the next character; `false` once the line is over.
  bool next() {
    if (_at >= _line.length) return false;
    final character = _line[_at++];
    switch (_quote) {
      case null:
        _outsideQuotes(character);
      case "'":
        _inSingleQuotes(character);
      case _:
        _inDoubleQuotes(character);
    }
    return true;
  }

  void _outsideQuotes(String character) {
    if (character.trim().isEmpty) {
      _end();
    } else if (character == '"' || (character == "'" && !_windows)) {
      _quote = character;
      _inWord = true;
    } else if (character == r'\' && !_windows) {
      _add(_escaped());
    } else {
      _add(character);
    }
  }

  void _inSingleQuotes(String character) {
    if (character == "'") {
      _quote = null;
    } else {
      _add(character);
    }
  }

  void _inDoubleQuotes(String character) {
    if (character == '"') {
      _quote = null;
    } else if (character == r'\' &&
        !_windows &&
        _at < _line.length &&
        (_line[_at] == '"' || _line[_at] == r'\')) {
      _add(_line[_at++]);
    } else {
      _add(character);
    }
  }

  /// The character after a backslash outside quotes, which it stands for;
  /// a backslash at the end of the line stands for itself.
  String _escaped() => _at < _line.length ? _line[_at++] : r'\';

  void _add(String character) {
    _word.write(character);
    _inWord = true;
  }

  void _end() {
    if (!_inWord) return;
    _words.add(_word.toString());
    _word.clear();
    _inWord = false;
  }

  /// The words, once the line is over.
  List<String> done() {
    if (_quote case final quote?) {
      throw FormatException('The quote $quote is not closed', _line);
    }
    _end();
    if (_words.isEmpty) {
      throw FormatException('The command line holds no word', _line);
    }
    return List.unmodifiable(_words);
  }
}
