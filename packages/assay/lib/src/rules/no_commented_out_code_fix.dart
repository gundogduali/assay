import 'package:analysis_server_plugin/edit/change_builder/change_builder.dart';
import 'package:analyzer/source/source_range.dart';
import 'package:assay/src/rule_core/rule_fix.dart';

/// The fix of `no_commented_out_code`: it deletes the comment a violation
/// covers, and nothing else; see [deletedRange].
const noCommentedOutCodeFix = RuleFix(
  description: 'Delete the commented-out code',
  write: _delete,
);

void _delete(FixSite site, DartFileEditBuilder builder) {
  if (deletedRange(site) case final range?) builder.addDeletion(range);
}

/// What the fix deletes at [site], a violation of `no_commented_out_code`:
/// the comment, and the white space that only stood beside it.
///
/// Code on a line of the comment stays: after code, the comment goes with
/// the white space before it; before code, with the white space after it.
/// Lines that the comment has to itself go as a whole, with their line
/// breaks, see [_wholeLines].
///
/// `null` when the text at [site] is not a comment, or more than one, with
/// only white space between them: nothing is deleted then. That is the case
/// where the violation is older than the text, as an editor can ask for the
/// fix of one.
SourceRange? deletedRange(FixSite site) {
  final text = site.unit.content;
  if (site.offset < 0 ||
      site.end > text.length ||
      !_isCommentsOnly(text.substring(site.offset, site.end))) {
    return null;
  }
  final lineStart = _lineStartAt(text, site.offset);
  final lineBreak = text.indexOf('\n', site.end);
  final lineEnd = lineBreak < 0 ? text.length : lineBreak;
  final before = text.substring(lineStart, site.offset);
  final after = text.substring(site.end, lineEnd);
  if (after.trim().isNotEmpty) {
    final spaceAfter = after.length - after.trimLeft().length;
    return SourceRange(site.offset, site.length + spaceAfter);
  }
  if (before.trim().isNotEmpty) {
    final start = lineStart + before.trimRight().length;
    // The line break stays, with a carriage return that is part of it.
    final end = after.endsWith('\r') ? lineEnd - 1 : lineEnd;
    return SourceRange(start, end - start);
  }
  return _wholeLines(
    text,
    lineStart,
    lineBreak < 0 ? text.length : lineBreak + 1,
  );
}

/// The lines of [text] from [start] up to [end], two places where lines
/// start, as the fix deletes them when the comment has them to itself.
///
/// So that no blank line is left where they stood, a blank line that stands
/// directly beside them goes with them where there is a blank line on their
/// other side as well: the one below them, or, where they end the text,
/// those above. Two blocks of code that the comment stood between stay
/// apart by one blank line, and the text ends where its last code line
/// ends.
SourceRange _wholeLines(String text, int start, int end) {
  final blankAbove =
      start == 0 || _isBlank(text, _lineStartAt(text, start - 1), start);
  final nextBreak = text.indexOf('\n', end);
  final nextEnd = nextBreak < 0 ? text.length : nextBreak + 1;
  final blankBelow = end == text.length || _isBlank(text, end, nextEnd);
  if (!blankAbove || !blankBelow) return SourceRange(start, end - start);
  if (end < text.length) return SourceRange(start, nextEnd - start);
  var from = start;
  while (from > 0 && _isBlank(text, _lineStartAt(text, from - 1), from)) {
    from = _lineStartAt(text, from - 1);
  }
  return SourceRange(from, end - from);
}

/// Where the line of [text] starts that [offset] is on.
int _lineStartAt(String text, int offset) =>
    offset == 0 ? 0 : text.lastIndexOf('\n', offset - 1) + 1;

/// Whether the text from [start] to [end] is white space only.
bool _isBlank(String text, int start, int end) =>
    text.substring(start, end).trim().isEmpty;

/// Whether [text] is one block comment, or end-of-line comments with only
/// white space between them.
bool _isCommentsOnly(String text) {
  if (text.startsWith(_blockStart)) {
    return text.length >= _blockStart.length + _blockEnd.length &&
        text.endsWith(_blockEnd);
  }
  return text.startsWith(_lineStart) &&
      text.split('\n').every((line) {
        final code = line.trim();
        return code.isEmpty || code.startsWith(_lineStart);
      });
}

const _blockStart = '/*';
const _blockEnd = '*/';
const _lineStart = '//';
