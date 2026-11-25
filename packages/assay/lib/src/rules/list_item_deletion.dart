/// What a fix deletes to take one item out of a list separated by commas,
/// an element of a collection literal or a type of a clause, and whether
/// a comment would go with it.
library;

import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/token.dart';
import 'package:analyzer/source/source_range.dart';

/// The range a fix deletes to take [item] out of the list it stands in:
/// with the comma after it and the space up to the next item; where the
/// comma after it ends the list, from the end of the token before it to
/// that comma; and where it is the last item, with the comma before it.
/// An item alone in its list is deleted alone.
SourceRange rangeTakingOutItem(AstNode item) {
  final next = item.endToken.next;
  final before = item.beginToken.previous;
  if (next != null && next.type == TokenType.COMMA) {
    final after = next.next;
    if (after != null && !_closes(after)) {
      return SourceRange(item.offset, after.offset - item.offset);
    }
    final start = before?.end ?? item.offset;
    return SourceRange(start, next.end - start);
  }
  if (before != null && before.type == TokenType.COMMA) {
    return SourceRange(before.offset, item.end - before.offset);
  }
  return SourceRange(item.offset, item.length);
}

/// Whether [token] closes a list: a bracket, a brace or a parenthesis.
bool _closes(Token token) =>
    token.type == TokenType.CLOSE_SQUARE_BRACKET ||
    token.type == TokenType.CLOSE_CURLY_BRACKET ||
    token.type == TokenType.CLOSE_PAREN;

/// Whether a comment stands inside [range]: before a token that starts
/// after the start of [range] and not after its end, among the tokens
/// from [first] on.
bool hasCommentInside(SourceRange range, Token first) {
  for (Token? token = first; token != null; token = token.next) {
    if (token.offset > range.end || token.isEof) return false;
    if (token.offset > range.offset && token.precedingComments != null) {
      return true;
    }
  }
  return false;
}
