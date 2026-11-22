import 'package:analyzer/dart/analysis/utilities.dart';
import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/token.dart';
import 'package:analyzer/source/line_info.dart';
import 'package:assay/src/rule_core/comment_tokens.dart';
import 'package:assay/src/rule_core/resolved_unit.dart';
import 'package:assay/src/suppression/suppression.dart';

/// The suppressions in the Dart source text [source], in source order.
///
/// The scan is pure: it reads nothing but [source]. A comment counts only
/// where the analyzer sees a comment, so the text of a string is never taken
/// for a suppression.
List<Suppression> scanSuppressions(String source) {
  final parsed = parseString(content: source, throwIfDiagnostics: false);
  return _suppressionsIn(parsed.unit, parsed.lineInfo, source);
}

/// The suppressions in the resolved compilation unit [unit], in source order.
///
/// The same answer as [scanSuppressions] gives for the text of the file, read
/// from the syntax tree a host already has.
List<Suppression> suppressionsOf(ResolvedUnit unit) =>
    _suppressionsIn(unit.unit, unit.lineInfo, unit.content);

/// [source] with every suppression comment in it turned into a plain
/// comment, or `null` when [source] has no such comment.
///
/// One letter of each comment changes and nothing else, so the text keeps
/// its length and its lines: a place in it is the same place in [source].
/// A host asks the analyzer for the compile errors of this text, because
/// the analyzer hands out no diagnostic that a suppression names, a compile
/// error included.
///
/// Every comment that starts as a suppression is turned, also one that
/// names no code: whatever the analyzer could take for a suppression is
/// gone from the text.
String? withoutSuppressions(String source) {
  // A text without the word has no suppression, and is not parsed for one.
  if (!source.contains(_suppressionWord)) return null;
  final parsed = parseString(content: source, throwIfDiagnostics: false);
  final text = StringBuffer();
  var copied = 0;
  for (final token in commentTokensOf(parsed.unit)) {
    final marker = _anyMarker.matchAsPrefix(token.lexeme);
    if (marker == null) continue;
    final word = token.offset + marker.end - '${marker.group(1)}:'.length;
    text
      ..write(source.substring(copied, word))
      ..write('_');
    copied = word + 1;
  }
  if (copied == 0) return null;
  text.write(source.substring(copied));
  return '$text';
}

/// The word both forms of a suppression start with.
const _suppressionWord = 'ignore';

/// How a comment starts that the analyzer could take for a suppression, for
/// one location or for a file, with any number of slashes.
final _anyMarker = RegExp('//+ *($_suppressionWord(?:_for_file)?):');

List<Suppression> _suppressionsIn(
  CompilationUnit unit,
  LineInfo lineInfo,
  String content,
) {
  final comments = [
    for (final token in commentTokensOf(unit))
      _Comment.of(token, lineInfo, content),
  ];
  // The comment that has each line to itself, if there is one: only such a
  // comment can be a justification. A block comment of several lines has
  // them all to itself; it is listed at the line it ends on.
  final ownLine = <int, _Comment>{
    for (final comment in comments)
      if (comment.startsItsLine && comment.endsItsLine)
        comment.endLine: comment,
  };
  return [
    for (final comment in comments)
      if (comment.named case final named?)
        _suppressionOf(
          comment,
          named,
          isJustified: ownLine[comment.line - 1]?.isPlain ?? false,
        ),
  ];
}

/// The suppression that [comment] is, which names [named].
Suppression _suppressionOf(
  _Comment comment,
  _NamedCodes named, {
  required bool isJustified,
}) => Suppression(
  line: comment.line,
  column: comment.column,
  scope: named.scope,
  appliesToLine: switch (named.scope) {
    SuppressionScope.file => null,
    SuppressionScope.line =>
      comment.startsItsLine ? comment.line + 1 : comment.line,
  },
  codes: List.unmodifiable(named.codes),
  isJustified: isJustified,
);

/// One comment of a file, with what the scan needs to know about it.
final class _Comment {
  _Comment._({
    required this.line,
    required this.column,
    required this.endLine,
    required this.startsItsLine,
    required this.endsItsLine,
    required this.named,
    required this.isPlain,
  });

  factory _Comment.of(Token token, LineInfo lineInfo, String content) {
    final location = lineInfo.getLocation(token.offset);
    final lineStart = lineInfo.getOffsetOfLine(location.lineNumber - 1);
    final endLine = lineInfo.getLocation(token.end).lineNumber;
    final nextLineStart = endLine < lineInfo.lineCount
        ? lineInfo.getOffsetOfLine(endLine)
        : content.length;
    final named = _NamedCodes.of(token.lexeme);
    return _Comment._(
      line: location.lineNumber,
      column: location.columnNumber,
      endLine: endLine,
      startsItsLine: content.substring(lineStart, token.offset).trim().isEmpty,
      endsItsLine: content.substring(token.end, nextLineStart).trim().isEmpty,
      named: named,
      isPlain:
          named == null &&
          (_plainLineComment.hasMatch(token.lexeme) ||
              _plainBlockComment.hasMatch(token.lexeme)),
    );
  }

  /// An end-of-line comment that is not a documentation comment and has some
  /// text.
  static final _plainLineComment = RegExp(r'^//(?!/)\s*\S');

  /// A block comment that is not a documentation comment and has some text:
  /// more than white space and the stars of its frame before its end.
  static final _plainBlockComment = RegExp(r'^/\*(?!\*)[\s*]*[^\s*](?!$)');

  /// The one-based line the comment starts on.
  final int line;

  /// The one-based column the comment starts at.
  final int column;

  /// The one-based line the comment ends on: [line], unless the comment is a
  /// block comment of several lines.
  final int endLine;

  /// Whether nothing but white space stands before the comment on its line.
  final bool startsItsLine;

  /// Whether nothing but white space stands after the comment on the line
  /// it ends on.
  final bool endsItsLine;

  /// What the comment silences, or `null` when it is not a suppression.
  final _NamedCodes? named;

  /// Whether the comment can be a justification: a plain comment, which is
  /// neither a documentation comment nor a suppression.
  final bool isPlain;
}

/// The scope and the codes that a suppression comment names.
final class _NamedCodes {
  _NamedCodes._(this.scope, this.codes);

  /// The suppression in the comment text [lexeme], or `null` when the comment
  /// is not one or names no code.
  static _NamedCodes? of(String lexeme) {
    for (final MapEntry(key: scope, value: marker) in _markers.entries) {
      final match = marker.matchAsPrefix(lexeme);
      if (match == null) continue;
      final codes = _codesIn(lexeme.substring(match.end));
      return codes.isEmpty ? null : _NamedCodes._(scope, codes);
    }
    return null;
  }

  /// How a suppression comment starts. The analyzer takes any number of
  /// slashes before a suppression for one location, and exactly two before a
  /// suppression for a file; only spaces may follow them.
  static final Map<SuppressionScope, RegExp> _markers = {
    SuppressionScope.file: RegExp('// *ignore_for_file:'),
    SuppressionScope.line: RegExp('//+ *ignore:'),
  };

  static final _whiteSpace = RegExp(r'\s*');
  static final _blanketForm = RegExp(
    r'type\s*=\s*([A-Za-z_][A-Za-z0-9_]*)',
    caseSensitive: false,
  );
  static final _name = RegExp(
    '([A-Za-z_][A-Za-z0-9_]*)(?:/([A-Za-z_][A-Za-z0-9_]*))?',
  );
  static final _nameEnd = RegExp(r'$|[\s,]');

  final SuppressionScope scope;
  final List<String> codes;

  /// The codes at the start of [text], the part of a suppression comment
  /// after its marker: names separated by commas. Whatever follows the last
  /// name is free text.
  static List<String> _codesIn(String text) {
    final codes = <String>[];
    var position = 0;
    while (true) {
      position = _afterWhiteSpace(text, position);
      final blanket = _blanketForm.matchAsPrefix(text, position);
      final name = blanket ?? _name.matchAsPrefix(text, position);
      if (name == null || _nameEnd.matchAsPrefix(text, name.end) == null) {
        return codes;
      }
      final code = _codeOf(name, isBlanket: blanket != null);
      if (code == null) return codes;
      codes.add(code);
      position = _afterWhiteSpace(text, name.end);
      if (position >= text.length || text[position] != ',') return codes;
      position++;
    }
  }

  /// The position in [text] after the white space that starts at
  /// [position].
  static int _afterWhiteSpace(String text, int position) =>
      _whiteSpace.matchAsPrefix(text, position)?.end ?? position;

  /// The code that [name] names, a match of the blanket form when
  /// [isBlanket] and of a name otherwise, or `null` when it is no code.
  static String? _codeOf(Match name, {required bool isBlanket}) {
    if (isBlanket) return 'type=${name.group(1)?.toLowerCase()}';
    if (name.group(2) case final pluginRule?) {
      return '${name.group(1)}/${pluginRule.toLowerCase()}';
    }
    final whole = name.group(0)?.toLowerCase();
    // `type` alone starts a blanket form that is not finished.
    return whole == 'type' ? null : '$whole';
  }
}
