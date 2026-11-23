import 'package:analysis_server_plugin/edit/change_builder/change_builder.dart';
import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/token.dart';
import 'package:assay/src/rule_core/rule_fix.dart';
import 'package:assay/src/rules/mounted_check_place.dart';

/// The fix of `setstate_after_await`: it adds `if (!mounted) return;`
/// directly before the statement that holds the `setState` call, so that
/// the call is not reached when the `State` has left the tree. While the
/// `State` is mounted the code does what it did; the fix removes nothing.
///
/// The violations after one gap share one check, before the first of them;
/// see [checkedStatementFor], which also says where the fix is not
/// available: where the function returns a value, in a `finally` block,
/// where `mounted` is not the `State`'s own, and where no check before a
/// statement removes the violation.
const setstateAfterAwaitFix = RuleFix(
  description: "Add 'if (!mounted) return;' before the call",
  write: _write,
  isAvailableAt: _isAvailableAt,
);

bool _isAvailableAt(FixSite site) => checkedStatementFor(site) != null;

void _write(FixSite site, DartFileEditBuilder builder) {
  if (checkedStatementFor(site) case final statement?) {
    final (offset, text) = _insertion(statement, site.unit.content);
    builder.addSimpleInsertion(offset, text);
  }
}

const _check = 'if (!mounted) return;';

/// Where the check goes before [statement] in [text], and what is inserted
/// there.
///
/// A statement that begins its line gets the check on a line of its own
/// above it, with the statement's indentation and the line break of the
/// line above: above the comments that stand on lines of their own directly
/// before the statement, so that a comment that speaks of the statement, a
/// suppression among them, stays with it. A statement that follows other
/// code on its line gets the check on that line, directly before it.
(int, String) _insertion(Statement statement, String text) {
  final lineStart = _lineStartAt(text, statement.offset);
  final indentation = text.substring(lineStart, statement.offset);
  if (indentation.trim().isNotEmpty) return (statement.offset, '$_check ');
  final lineBreak = lineStart > 1 && text[lineStart - 2] == '\r'
      ? '\r\n'
      : '\n';
  final at = _commentsStartOf(statement, text) ?? statement.offset;
  return (_lineStartAt(text, at), '$indentation$_check$lineBreak');
}

/// Where the first of the comments before [statement] in [text] starts
/// that begins its line, or `null` where none does. A comment at the end
/// of the line of the code before the statement is that code's.
int? _commentsStartOf(Statement statement, String text) {
  for (
    Token? comment = statement.beginToken.precedingComments;
    comment != null && comment.offset < statement.offset;
    comment = comment.next
  ) {
    final lineStart = _lineStartAt(text, comment.offset);
    if (text.substring(lineStart, comment.offset).trim().isEmpty) {
      return comment.offset;
    }
  }
  return null;
}

/// Where the line of [text] starts that [offset] is on.
int _lineStartAt(String text, int offset) =>
    offset == 0 ? 0 : text.lastIndexOf('\n', offset - 1) + 1;
