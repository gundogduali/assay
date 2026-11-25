/// What the rules of needless statements ask of the code they remove or
/// lift out of the statement around it: whether a statement always leaves
/// the code it stands in, and the text of a block's statements at the
/// indentation of the statement the block belongs to.
library;

import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/token.dart';
import 'package:analyzer/source/source_range.dart';
import 'package:assay/src/rules/source_lines.dart';

/// Whether [statement] never completes normally, whatever its values are:
/// a `return`, a `throw` or a `rethrow`, a `break` or a `continue` without
/// a label, an expression of the type `Never`, as a call of `exit` is, a
/// block that holds one of them on its own level, or an `if` with an
/// `else` whose branches both leave.
///
/// A jump with a label is not counted, since it may land right after the
/// statement; nor is a `try`, whose `catch` may complete, nor a loop or a
/// `switch`.
bool alwaysLeaves(Statement statement) => switch (statement) {
  ReturnStatement() => true,
  BreakStatement(:final label) ||
  ContinueStatement(:final label) => label == null,
  ExpressionStatement(:final expression) =>
    switch (expression.unParenthesized) {
      ThrowExpression() || RethrowExpression() => true,
      final Expression value => value.staticType?.isBottom ?? false,
    },
  Block(:final statements) => statements.any(alwaysLeaves),
  IfStatement(:final thenStatement, :final elseStatement?) =>
    alwaysLeaves(thenStatement) && alwaysLeaves(elseStatement),
  _ => false,
};

/// Whether [statement] stands in a list of statements, of a block or of a
/// case of a `switch`, where the statements of a block can take its place.
bool standsAmongStatements(Statement statement) =>
    statement.parent is Block || statement.parent is SwitchMember;

/// Whether a comment stands before any token from [first] to [last].
bool hasCommentBetween(Token first, Token last) {
  for (Token? token = first; token != null; token = token.next) {
    if (token.precedingComments != null) return true;
    if (token == last || token.isEof) break;
  }
  return false;
}

/// Whether a fix can take [statement] out of [content] without taking a
/// comment with it: none stands before it, and nothing after it on its
/// line, where the deletion would move it to the line before.
bool isDeletableAlone(Statement statement, String content) =>
    statement.beginToken.precedingComments == null &&
    content
            .substring(statement.end, lineEndAt(content, statement.end))
            .trim() ==
        '';

/// The range a fix deletes to take [entity] out: from the end of the
/// token before it to its own end, so that the line break and the
/// indentation before it go with it.
SourceRange rangeTakingOut(AstNode entity) {
  final before = entity.beginToken.previous;
  final start = before == null ? entity.offset : before.end;
  return SourceRange(start, entity.end - start);
}

/// The statements of [body] as they read when they stand in the place of
/// [owner], the statement that [body] belongs to, in [content]: each line
/// at the indentation of [owner], every line but the first after a line
/// break. `null` where they cannot be lifted out safely.
///
/// They cannot be where [owner] does not begin its line, where [body]
/// declares a name on its own level, which would then reach the code
/// after [owner], or where a string of it spans lines, whose text would
/// change with the indentation. A block must have its brackets on lines
/// of their own and every line indented at least as its first statement
/// is; a statement that is no block must be written on one line.
String? liftedStatements(Statement body, Statement owner, String content) {
  final indentation = indentationAt(content, owner.offset);
  if (indentation == null || _spansLinesInString(body)) return null;
  if (body is! Block) return _oneLine(body, content);
  final inner = _innerLines(body, content);
  if (inner == null) return null;
  final lineBreak = lineBreakOf(content);
  return [
    for (final line in inner.lines)
      if (line.isEmpty)
        ''
      else
        '$indentation${line.substring(inner.indent.length)}',
  ].join(lineBreak).substring(indentation.length);
}

/// The text of [statement], no block, in [content], where it is written on
/// one line and declares nothing.
String? _oneLine(Statement statement, String content) {
  final text = content.substring(statement.offset, statement.end);
  return text.contains('\n') || _declares(statement) ? null : text;
}

/// The lines between the brackets of [block] in [content], without the
/// line breaks, with the indentation of its first statement; `null` where
/// the block is empty or declares a name on its own level, a bracket
/// shares its line with code or a line is indented less.
({List<String> lines, String indent})? _innerLines(
  Block block,
  String content,
) {
  if (block.statements.isEmpty || block.statements.any(_declares)) {
    return null;
  }
  final open = block.leftBracket;
  final close = block.rightBracket;
  final first = block.statements.first;
  final firstStart = first.beginToken.precedingComments?.offset ?? first.offset;
  final indent = indentationAt(content, firstStart);
  if (indent == null ||
      indentationAt(content, close.offset) == null ||
      content.substring(open.end, lineEndAt(content, open.end)).trim() != '') {
    return null;
  }
  final lines = _linesIndentedBy(
    content.substring(
      lineStartAt(content, firstStart),
      lineStartAt(content, close.offset),
    ),
    indent,
  );
  return lines == null ? null : (lines: lines, indent: indent);
}

/// The lines of [text], a blank one as an empty line, where each line
/// that is not blank starts with [indent]; otherwise `null`.
List<String>? _linesIndentedBy(String text, String indent) {
  final lines = text.trimRight().split(RegExp(r'\r?\n'));
  if (lines.any((line) => line.trim().isNotEmpty && !line.startsWith(indent))) {
    return null;
  }
  return [
    for (final line in lines)
      if (line.trim().isEmpty) '' else line,
  ];
}

/// Whether [statement] declares a name in the block it stands in.
bool _declares(Statement statement) =>
    statement is VariableDeclarationStatement ||
    statement is FunctionDeclarationStatement ||
    statement is PatternVariableDeclarationStatement;

/// Whether a string of [node] spans lines.
bool _spansLinesInString(AstNode node) {
  for (Token? token = node.beginToken; token != null; token = token.next) {
    if (token.type == TokenType.STRING && token.lexeme.contains('\n')) {
      return true;
    }
    if (token == node.endToken || token.isEof) break;
  }
  return false;
}
