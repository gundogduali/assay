import 'package:analyzer/dart/ast/token.dart';
import 'package:assay/src/rule_core/comment_tokens.dart';
import 'package:assay/src/rule_core/resolved_unit.dart';
import 'package:assay/src/rule_core/rule.dart';
import 'package:assay/src/rule_core/rule_parameters.dart';
import 'package:assay/src/rule_core/tier.dart';
import 'package:assay/src/rule_core/violation.dart';
import 'package:assay/src/rules/code_text.dart';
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
/// therefore read together with the runs that follow it across blank lines;
/// together they are one violation when together they are code.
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
  List<Violation> violationsIn(ResolvedUnit unit, RuleParameters parameters) {
    final comments = _commentsOf(unit);
    final violations = <Violation>[];
    var start = 0;
    while (start < comments.length) {
      final end = _endOfCodeFrom(start, comments, unit.content);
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
      if (comment.isRun &&
          previous != null &&
          previous.isRun &&
          previous.endLine == comment.endLine - 1) {
        previous.extendBy(comment.first, comment.text);
      } else {
        comments.add(comment);
      }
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
    // The line the last documentation comment ends on, with the end-of-line
    // comments that go on directly below it.
    int? documentationEnd;
    for (final token in commentTokensOf(unit.unit)) {
      final text = _textOf(token.lexeme);
      final isBlock = token.lexeme.startsWith(_blockStart);
      final line = lines.getLocation(token.offset).lineNumber;
      final endLine = lines.getLocation(token.end).lineNumber;
      final startsItsLine = unit.content
          .substring(lines.getOffsetOfLine(line - 1), token.offset)
          .trim()
          .isEmpty;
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

  /// The index of the comment that ends the piece of code which starts with
  /// the comment at [start] of [comments], or `null` when no code starts
  /// there.
  ///
  /// That piece is the comment at [start] alone when it is code. When it is
  /// a run that leaves a bracket open, it goes on over the runs that follow
  /// it in [content] with only blank lines between, up to the first with
  /// which the whole is code.
  static int? _endOfCodeFrom(
    int start,
    List<_Comment> comments,
    String content,
  ) {
    final text = StringBuffer(comments[start].text);
    var end = start;
    while (!isDartCode('$text')) {
      final next = end + 1;
      if (next == comments.length ||
          !comments[end].isRun ||
          !comments[next].isRun ||
          !_leavesBracketOpen('$text') ||
          content
              .substring(comments[end].last.end, comments[next].first.offset)
              .trim()
              .isNotEmpty) {
        return null;
      }
      text.write('\n\n${comments[next].text}');
      end = next;
    }
    return end;
  }

  /// Whether [text] opens more brackets than it closes.
  static bool _leavesBracketOpen(String text) {
    var open = 0;
    for (var index = 0; index < text.length; index++) {
      if (_opening.contains(text[index])) open++;
      if (_closing.contains(text[index])) open--;
    }
    return open > 0;
  }

  static const _opening = '{([';
  static const _closing = '})]';
}

/// One comment as the rule judges it: a block comment, an end-of-line
/// comment after code, or a run of end-of-line comments on consecutive
/// lines.
final class _Comment {
  _Comment(this.first, this.text, this.endLine, {required this.isRun})
    : last = first;

  /// The first comment token, and the only one unless this is a run of
  /// several lines.
  final Token first;

  /// The last comment token.
  Token last;

  /// What the comment says: its text without the characters that make it a
  /// comment, the lines of a run joined.
  String text;

  /// The one-based line the comment ends on.
  int endLine;

  /// Whether this is a run: end-of-line comments that stand alone on their
  /// lines. Only a run takes further lines.
  final bool isRun;

  /// Makes [token], the end-of-line comment on the next line, which says
  /// [text], the last line of this run.
  void extendBy(Token token, String text) {
    last = token;
    this.text = '${this.text}\n$text';
    endLine++;
  }
}
