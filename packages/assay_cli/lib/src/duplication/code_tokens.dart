import 'dart:typed_data';

import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/token.dart';
import 'package:analyzer/source/line_info.dart';
import 'package:assay_cli/src/duplication/generated_code.dart';

/// The words that the tokens of the code are normalised to, each by a small
/// number of its own.
///
/// One dictionary serves one run of the detector of duplicated code, so
/// that the same word has the same number in every file of the run, and
/// the numbers of two files compare.
final class TokenDictionary {
  /// The word that every string literal is normalised to, and every part of
  /// an interpolated one.
  static const String stringLiteral = '<string>';

  /// The word that every numeric literal is normalised to.
  static const String numberLiteral = '<number>';

  final Map<String, int> _numbers = {};
  final List<String> _words = [];
  final List<bool> _names = [];

  /// The number of [word]: the one it was given when it was first asked
  /// for, the next free one then.
  int idOf(String word) => _numbers[word] ??= _added(word);

  int _added(String word) {
    _words.add(word);
    _names.add(_isName(word));
    return _words.length - 1;
  }

  /// The number of a word that no token has, and that no other call
  /// gives: what stands for a section of generated code, so that no copy
  /// is found across it.
  int idOfNoOtherPlace() => _added('<generated code ${_words.length}>');

  /// The word whose number is [id].
  String wordOf(int id) => _words[id];

  /// Whether the word whose number is [id] is a name: of a class, a
  /// function, a variable, a field or a named argument, and not a keyword,
  /// a literal or punctuation. A keyword that the language lets a name be,
  /// as `get` or `required`, counts as a keyword wherever it stands, so
  /// that the same word is always the same.
  bool isName(int id) => _names[id];

  static bool _isName(String word) =>
      _nameStart.hasMatch(word) && Keyword.keywords[word] == null;

  /// The first character of a name.
  static final RegExp _nameStart = RegExp(r'^[A-Za-z_$]');

  /// The number of words in the dictionary: every number is below it.
  int get length => _words.length;
}

/// The tokens of the code of one Dart file as the detector of duplicated
/// code reads them, with the lines the code lies on.
///
/// The tokens are those of the analyzer's own token stream of the file,
/// each normalised to a word of a [TokenDictionary]. A comment is no token
/// and is in none of them. Left out are the tokens of every directive
/// (`library`, `import`, `export`, `part` and `part of`, with their
/// annotations), the script tag, a comma directly before a closing
/// parenthesis, bracket, brace or angle bracket (the trailing comma, which
/// the formatter adds and removes), a token the parser made up where the
/// code is incomplete, and every token of a section of generated code
/// ([GeneratedSections]), whose lines are still code lines: a section is
/// one token in their place, of a word that no other token has
/// ([TokenDictionary.idOfNoOtherPlace]), so that the code before it and
/// the code after it are never read as one, and no copy is found across
/// it. Every string
/// literal, and every part of an interpolated one, raw and multi-line ones
/// too, is the word [TokenDictionary.stringLiteral]; every numeric literal
/// is [TokenDictionary.numberLiteral]. Every other token, an identifier, a
/// keyword (`const` and `new` among them), an operator or punctuation, is
/// its text as written.
///
/// So two copies of code that differ only in their texts and numbers, in
/// their comments, blank lines, indentation and line breaks, or in a
/// trailing comma, have the same tokens; two that differ in a name do not.
final class CodeTokens {
  CodeTokens._({
    required this.words,
    required this.ids,
    required this.starts,
    required this.ends,
    required this.lines,
    required this.codeLines,
  });

  /// Reads the tokens of [unit], whose lines [lines] gives, with the words
  /// numbered by [words].
  factory CodeTokens.of(
    CompilationUnit unit,
    LineInfo lines,
    TokenDictionary words,
  ) {
    final ids = <int>[];
    final starts = <int>[];
    final ends = <int>[];
    void add(Token token, int id) {
      ids.add(id);
      starts.add(token.offset);
      ends.add(token.end);
    }

    final codeLines = _CodeLines(lines);
    final directives = _Directives(unit);
    final generated = GeneratedSections();
    var inGenerated = false;
    for (
      Token? token = unit.beginToken;
      token != null && !token.isEof;
      token = token.next
    ) {
      if (token.isSynthetic) continue;
      codeLines.add(token);
      final wasInGenerated = inGenerated;
      inGenerated = generated.hold(token);
      if (inGenerated && !wasInGenerated) {
        add(token, words.idOfNoOtherPlace());
      }
      if (directives.hold(token) || inGenerated || _isLeftOut(token)) {
        continue;
      }
      add(token, words.idOf(_wordOf(token)));
    }
    return CodeTokens._(
      words: words,
      ids: Int32List.fromList(ids),
      starts: Int32List.fromList(starts),
      ends: Int32List.fromList(ends),
      lines: lines,
      codeLines: Int32List.fromList(codeLines.found),
    );
  }

  /// The dictionary of the words of [ids], which the tokens of every other
  /// file of the same detection share.
  final TokenDictionary words;

  /// The number of the normalised word of each token, in the order of the
  /// tokens in the file.
  final Int32List ids;

  /// The offset of the first character of each token.
  final Int32List starts;

  /// The offset directly after the last character of each token.
  final Int32List ends;

  /// The lines of the file.
  final LineInfo lines;

  /// The code lines of the file, in order: each line, counted from one,
  /// that a token lies on (see [codeLinesOf]).
  final Int32List codeLines;

  /// The number of tokens.
  int get length => ids.length;

  /// The line, counted from one, of the character at [offset].
  int lineOf(int offset) => lines.getLocation(offset).lineNumber;

  /// The line, counted from one, that the token at [index] starts on.
  int firstLineOf(int index) => lineOf(starts[index]);

  /// The line, counted from one, that the token at [index] ends on.
  int lastLineOf(int index) => lineOf(ends[index] - 1);

  /// The word of [token] once normalised.
  static String _wordOf(Token token) {
    final type = token.type;
    if (type == TokenType.STRING) return TokenDictionary.stringLiteral;
    if (_numbers.contains(type)) return TokenDictionary.numberLiteral;
    return token.lexeme;
  }

  /// The types of the tokens of numeric literals.
  static const Set<TokenType> _numbers = {
    TokenType.INT,
    TokenType.INT_WITH_SEPARATORS,
    TokenType.DOUBLE,
    TokenType.DOUBLE_WITH_SEPARATORS,
    TokenType.HEXADECIMAL,
    TokenType.HEXADECIMAL_WITH_SEPARATORS,
  };

  /// Whether [token], a token outside every directive, is left out: the
  /// script tag, and a trailing comma.
  static bool _isLeftOut(Token token) {
    final type = token.type;
    if (type == TokenType.SCRIPT_TAG) return true;
    return type == TokenType.COMMA && _closings.contains(token.next?.type);
  }

  /// The types of the tokens that a trailing comma stands before.
  static const Set<TokenType> _closings = {
    TokenType.CLOSE_PAREN,
    TokenType.CLOSE_SQUARE_BRACKET,
    TokenType.CLOSE_CURLY_BRACKET,
    TokenType.GT,
  };
}

/// The code lines of [unit], whose lines [lines] gives, in order: each line,
/// counted from one, that a token lies on, a token that spans several
/// lines, as a multi-line string does, counting each of them, and the
/// tokens of the directives and the script tag counting too. A line that
/// holds nothing but a comment, a doc comment among them, is no code line,
/// and neither is a blank one.
List<int> codeLinesOf(CompilationUnit unit, LineInfo lines) {
  final codeLines = _CodeLines(lines);
  for (
    Token? token = unit.beginToken;
    token != null && !token.isEof;
    token = token.next
  ) {
    if (!token.isSynthetic) codeLines.add(token);
  }
  return codeLines.found;
}

/// The code lines of a file, collected token by token in their order.
final class _CodeLines {
  _CodeLines(this._lines);

  final LineInfo _lines;

  /// The lines found so far, in order.
  final List<int> found = [];

  /// Adds the lines [token] lies on, a token that comes after every one
  /// added before it.
  void add(Token token) {
    final first = _lines.getLocation(token.offset).lineNumber;
    final last = _lines.getLocation(token.end - 1).lineNumber;
    final from = found.isEmpty || found.last < first ? first : found.last + 1;
    for (var line = from; line <= last; line++) {
      found.add(line);
    }
  }
}

/// Where the directives of a unit are, asked of its tokens in their order.
final class _Directives {
  _Directives(CompilationUnit unit) : _all = unit.directives;

  final List<Directive> _all;

  /// The directive that the next token asked about may lie in, the first
  /// that does not end before it.
  int _next = 0;

  /// Whether [token], a token after every one asked about before it, lies
  /// in a directive.
  bool hold(Token token) {
    final offset = token.offset;
    while (_next < _all.length && _all[_next].end <= offset) {
      _next++;
    }
    return _next < _all.length && _all[_next].offset <= offset;
  }
}
