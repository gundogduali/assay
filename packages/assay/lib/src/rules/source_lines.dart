/// The lines of a source text as a fix that adds lines reads them: where a
/// line starts and ends, how it is indented, and which line break the file
/// uses.
library;

import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/token.dart';

/// Where the line of [text] starts that [offset] is on.
int lineStartAt(String text, int offset) =>
    offset == 0 ? 0 : text.lastIndexOf('\n', offset - 1) + 1;

/// Where the line of [text] ends that [offset] is on: the offset of its
/// line break, or the end of [text] on its last line.
int lineEndAt(String text, int offset) {
  final newline = text.indexOf('\n', offset);
  if (newline == -1) return text.length;
  return newline > 0 && text[newline - 1] == '\r' ? newline - 1 : newline;
}

/// The white space before [offset] on its line of [text], or `null` where
/// something else stands there: what [offset] starts does not begin its
/// line.
String? indentationAt(String text, int offset) {
  final indentation = text.substring(lineStartAt(text, offset), offset);
  return indentation.trim().isEmpty ? indentation : null;
}

/// Whether nothing but white space and a `//` comment follows [offset] on
/// its line of [text].
bool endsItsLine(String text, int offset) {
  final rest = text.substring(offset, lineEndAt(text, offset)).trimLeft();
  return rest.isEmpty || rest.startsWith('//');
}

/// The line break of [text]: that of its first line, `\n` where it has
/// only one line.
String lineBreakOf(String text) {
  final newline = text.indexOf('\n');
  return newline > 0 && text[newline - 1] == '\r' ? '\r\n' : '\n';
}

/// Where the first of the comments before [statement] in [text] starts
/// that begins its line, or `null` where none does. A comment at the end
/// of the line of the code before the statement is that code's.
int? ownLineCommentsStartOf(Statement statement, String text) {
  for (
    Token? comment = statement.beginToken.precedingComments;
    comment != null && comment.offset < statement.offset;
    comment = comment.next
  ) {
    if (indentationAt(text, comment.offset) != null) return comment.offset;
  }
  return null;
}
