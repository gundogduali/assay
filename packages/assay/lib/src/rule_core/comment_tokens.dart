import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/token.dart';

/// Every comment of [unit], in source order. A comment hangs before the token
/// that follows it; the comments at the end of a file hang before its last,
/// empty token.
Iterable<Token> commentTokensOf(CompilationUnit unit) sync* {
  Token? token = unit.beginToken;
  while (token != null) {
    Token? comment = token.precedingComments;
    while (comment != null) {
      yield comment;
      comment = comment.next;
    }
    token = token.isEof ? null : token.next;
  }
}
