import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/token.dart';
import 'package:analyzer/source/line_info.dart';
import 'package:assay/src/metrics/function_syntax.dart';

/// The length of [function]: the number of lines of its body that carry
/// code. [lineInfo] says where the lines of its file start.
///
/// The body runs from its opening brace, or from the arrow of an expression
/// body, to its end. A line carries code when at least one token of the body
/// is on it: a blank line and a line that holds only a comment are not
/// counted, and every line of a string that runs over several lines is.
/// What stands before the body, the signature and the initializers of a
/// constructor, is not part of it. A function with no body has length 0.
///
/// The lines of a function declared inside [function] are lines of its body
/// and are counted here as well.
int functionLengthOf(FunctionSyntax function, LineInfo lineInfo) {
  final body = function.body;
  if (body is EmptyFunctionBody) return 0;

  final lines = <int>{};
  final last = body.endToken;
  Token? token = body.beginToken;
  while (token != null) {
    final firstLine = lineInfo.getLocation(token.offset).lineNumber;
    final lastOffset = token.length == 0 ? token.offset : token.end - 1;
    final lastLine = lineInfo.getLocation(lastOffset).lineNumber;
    for (var line = firstLine; line <= lastLine; line++) {
      lines.add(line);
    }
    token = identical(token, last) || token.isEof ? null : token.next;
  }
  return lines.length;
}
