import 'package:analyzer/dart/ast/token.dart';
import 'package:assay/src/rule_core/comment_tokens.dart';
import 'package:assay/src/rule_core/line_edges.dart';
import 'package:assay/src/rule_core/resolved_unit.dart';
import 'package:assay/src/rule_core/rule.dart';
import 'package:assay/src/rule_core/rule_fix.dart';
import 'package:assay/src/rule_core/rule_parameters.dart';
import 'package:assay/src/rule_core/tier.dart';
import 'package:assay/src/rule_core/violation.dart';
import 'package:assay/src/rules/code_text.dart';
import 'package:assay/src/rules/no_commented_out_code_fix.dart';
import 'package:assay/src/suppression/suppression_scanner.dart';

/// Reports each comment that is code which was commented out.
///
/// A comment is judged as a whole. It is a block comment, an end-of-line
/// comment after code, or a run of end-of-line comments that stand alone on
/// consecutive lines. It is a violation when its whole text is Dart:
/// statements, declarations, directives or class members that parse without
/// an error. A comment that is code only in part is prose with an example in
/// it, and is not reported.
///
/// Commented-out code often has blank lines in it that were left as they
/// were. A run that is no code by itself and leaves a bracket open is
/// therefore read together with the runs that follow it across blank lines,
/// up to the run that closes the last of its brackets; together they are one
/// violation when together they are code.
///
/// What that costs is bounded. The brackets are counted run by run, and the
/// runs are parsed together once, when the count is back at none open. And
/// the runs that one file has joined that way are, taken together, never
/// longer than a fixed multiple of the file: past that, a run is judged
/// alone.
///
/// Never reported: a documentation comment, with the end-of-line comments
/// that go on directly below it; a suppression, and the comment directly
/// above it, which is its justification. Neither is a comment that parses
/// only because prose can look like Dart: one with a line that starts with
/// a word in capitals such as `TODO`, or with an abbreviation such as
/// `e.g.` in it; a statement that has a label or only reads a value; a
/// declaration whose type is a lower-case name that Dart does not have; a
/// method with no body.
///
/// Each violation covers the whole comment: from the start of its first
/// line to the end of its last.
///
/// Its fix deletes the comment and nothing else, see
/// [noCommentedOutCodeFix].
final class NoCommentedOutCode extends Rule {
  /// Creates the rule.
  const NoCommentedOutCode();

  @override
  String get name => 'no_commented_out_code';

  @override
  Tier get tier => Tier.advisory;

  @override
  RuleScope get scope => RuleScope.dart;

  @override
  String get message =>
      'This comment is code that was commented out: nothing compiles or '
      'tests it, and nothing says whether it is still right.';

  @override
  String get howToFix =>
      'Delete the comment; version control keeps the code that stood here.';

  @override
  RuleFix get fix => noCommentedOutCodeFix;

  @override
  List<Violation> violationsIn(ResolvedUnit unit, RuleParameters parameters) {
    final comments = _commentsOf(unit);
    final pieces = _CodePieces(comments, joinable: unit.content.length);
    final violations = <Violation>[];
    var start = 0;
    while (start < comments.length) {
      final end = pieces.endOfCodeFrom(start);
      if (end == null) {
        start++;
      } else {
        violations.add(
          violationBetween(unit, comments[start].first, comments[end].last),
        );
        start = end + 1;
      }
    }
    return violations;
  }

  /// The comments of [unit] that the rule judges, in source order, each run
  /// of end-of-line comments as one.
  static List<_Comment> _commentsOf(ResolvedUnit unit) {
    final comments = <_Comment>[];
    for (final comment in _judgedCommentsOf(unit)) {
      final previous = comments.lastOrNull;
      final followsRun = comment.isRun && previous != null && previous.isRun;
      if (followsRun && previous.endLine == comment.endLine - 1) {
        previous.extendBy(comment);
        continue;
      }
      comment.goesOnAcrossBlankLines =
          followsRun &&
          unit.content
              .substring(previous.last.end, comment.first.offset)
              .trim()
              .isEmpty;
      comments.add(comment);
    }
    return comments;
  }

  /// The comments of [unit] that the rule judges, in source order, each
  /// comment token as a comment of its own: none that is a documentation
  /// comment or goes on directly below one, a suppression or the
  /// justification of one.
  static Iterable<_Comment> _judgedCommentsOf(ResolvedUnit unit) sync* {
    final (:suppressionLines, :justificationLines) = _suppressionLinesOf(unit);
    final lines = unit.lineInfo;
    // A line is read once for all its comments.
    final edges = LineEdges(lines, unit.content);
    // The line the last documentation comment ends on, with the end-of-line
    // comments that go on directly below it.
    int? documentationEnd;
    for (final token in commentTokensOf(unit.unit)) {
      final text = _textOf(token.lexeme);
      final isBlock = token.lexeme.startsWith(_blockStart);
      final line = lines.getLocation(token.offset).lineNumber;
      final endLine = lines.getLocation(token.end).lineNumber;
      final startsItsLine = edges.nothingBefore(token.offset);
      final isOfRun = !isBlock && startsItsLine;
      if (text == null || (isOfRun && line - 1 == documentationEnd)) {
        documentationEnd = endLine;
        continue;
      }
      if (!isBlock && suppressionLines.contains(line)) continue;
      if (startsItsLine && justificationLines.contains(endLine)) continue;
      yield _Comment(token, text, endLine, isRun: isOfRun);
    }
  }

  /// The lines of [unit] that hold a suppression, and the lines above
  /// them, where the justification of a suppression stands.
  static ({Set<int> suppressionLines, Set<int> justificationLines})
  _suppressionLinesOf(ResolvedUnit unit) {
    final suppressions = suppressionsOf(unit);
    return (
      suppressionLines: {
        for (final suppression in suppressions) suppression.line,
      },
      justificationLines: {
        for (final suppression in suppressions) suppression.line - 1,
      },
    );
  }

  /// The text of the comment written as [lexeme], without the characters
  /// that make it a comment, or `null` for a comment the rule never judges:
  /// a documentation comment, and a block comment that does not end.
  static String? _textOf(String lexeme) {
    if (lexeme.startsWith('///') || lexeme.startsWith('/**')) return null;
    if (!lexeme.startsWith(_blockStart)) return lexeme.substring(2);
    return lexeme.length >= _blockStart.length + _blockEnd.length &&
            lexeme.endsWith(_blockEnd)
        ? lexeme.substring(_blockStart.length, lexeme.length - _blockEnd.length)
        : null;
  }

  static const _blockStart = '/*';
  static const _blockEnd = '*/';
}

/// Finds the pieces of code among the comments of one file: a comment that
/// is code, or runs that are code together across the blank lines between
/// them.
final class _CodePieces {
  /// Creates the finder for [_comments], the comments of a file whose text
  /// is [joinable] characters long.
  _CodePieces(this._comments, {required int joinable})
    : _joinable = joinable * _joinedPerCharacter;

  final List<_Comment> _comments;

  /// How many characters of further runs the starts of the file may still
  /// join. A join costs the length of the run it adds, and no run is added
  /// once this is spent, so the joining of a whole file reads a multiple of
  /// the file and no more, however its comments are made.
  int _joinable;

  /// How many characters the starts of a file may join for each character of
  /// the file. Code with blank lines in it is joined once, at its own
  /// length; only runs that open brackets inside one another without ever
  /// being code come near this.
  static const _joinedPerCharacter = 8;

  /// The index of the comment that ends the piece of code which starts with
  /// the comment at [start], or `null` when no code starts there.
  ///
  /// That piece is the comment at [start] alone when it is code. When it is
  /// a run that leaves a bracket open, the piece goes on over the runs that
  /// follow it with only blank lines between, up to the one that closes the
  /// last bracket, if the whole is code then.
  int? endOfCodeFrom(int start) {
    if (DartReading.of(_comments[start].text).isCode) return start;
    final end = _closingRunAfter(start);
    if (end == null) return null;
    final joined = [
      for (var index = start; index <= end; index++) _comments[index].text,
    ].join(_blankLine);
    return DartReading.of(joined).isCode ? end : null;
  }

  /// The index of the first run after the one at [start] with which no
  /// bracket that the runs from [start] on open is left open, or `null`
  /// when the run at [start] leaves none open, when the runs that go on
  /// from it across blank lines end before the brackets are closed, or when
  /// the file has no more to join.
  int? _closingRunAfter(int start) {
    var open = _comments[start].openBrackets;
    var end = start;
    while (open > 0) {
      final next = end + 1;
      if (next == _comments.length || !_comments[next].goesOnAcrossBlankLines) {
        return null;
      }
      _joinable -= _comments[next].length + _blankLine.length;
      if (_joinable < 0) return null;
      open += _comments[next].openBrackets;
      end = next;
    }
    return end == start ? null : end;
  }

  static const _blankLine = '\n\n';
}

/// One comment as the rule judges it: a block comment, an end-of-line
/// comment after code, or a run of end-of-line comments on consecutive
/// lines.
final class _Comment {
  _Comment(this.first, String text, this.endLine, {required this.isRun})
    : last = first,
      _text = StringBuffer(text),
      openBrackets = _openBracketsIn(text);

  /// The first comment token, and the only one unless this is a run of
  /// several lines.
  final Token first;

  /// The last comment token.
  Token last;

  final StringBuffer _text;

  /// What the comment says: its text without the characters that make it a
  /// comment, the lines of a run joined.
  String get text => '$_text';

  /// The number of characters of [text].
  int get length => _text.length;

  /// How many more brackets [text] opens than it closes; below zero when it
  /// closes more. A bracket in a string of one line does not count.
  int openBrackets;

  /// The one-based line the comment ends on.
  int endLine;

  /// Whether this is a run: end-of-line comments that stand alone on their
  /// lines. Only a run takes further lines.
  final bool isRun;

  /// Whether this is a run that follows another run with only blank lines
  /// between the two, so that the code of that run can go on in this one.
  bool goesOnAcrossBlankLines = false;

  /// Makes [line], the end-of-line comment on the next line, the last line
  /// of this run.
  void extendBy(_Comment line) {
    last = line.last;
    _text
      ..write('\n')
      ..write(line._text);
    openBrackets += line.openBrackets;
    endLine = line.endLine;
  }

  /// How many more brackets [text] opens than it closes. A bracket between
  /// two quotes of one line stands in a string and is left out.
  static int _openBracketsIn(String text) {
    var open = 0;
    String? quote;
    for (var index = 0; index < text.length; index++) {
      final character = text[index];
      if (quote == null) {
        quote = _quotes.contains(character) ? character : null;
        open += _brackets[character] ?? 0;
      } else if (character == _escape) {
        index++;
      } else if (character == quote || character == _lineEnd) {
        quote = null;
      }
    }
    return open;
  }

  static const _quotes = {"'", '"'};
  static const _escape = r'\';
  static const _lineEnd = '\n';

  /// What each bracket adds to the number of open brackets.
  static const _brackets = {'{': 1, '(': 1, '[': 1, '}': -1, ')': -1, ']': -1};
}
