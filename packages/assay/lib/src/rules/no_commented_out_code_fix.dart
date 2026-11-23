import 'package:analysis_server_plugin/edit/change_builder/change_builder.dart';
import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/token.dart';
import 'package:analyzer/source/source_range.dart';
import 'package:assay/src/rule_core/rule_fix.dart';

/// The fix of `no_commented_out_code`: it deletes the comment a violation
/// covers, and nothing else; see [deletedRange]. Where the code on the two
/// sides of the comment would join into one token, it writes one space in
/// its place; see [_wouldJoin]. Where the comment is all that a pair of
/// braces holds, it leaves `{}`; see [_emptiedBraces].
///
/// The fix is not available where the comment stands in a block that
/// holds no statement and that a lint the presets switch on reports once
/// it is empty, see [_leavesReportedEmptyBlock]: deleting a comment must
/// not make a violation of another rule.
const noCommentedOutCodeFix = RuleFix(
  description: 'Delete the commented-out code',
  write: _delete,
  isAvailableAt: _isAvailableAt,
);

bool _isAvailableAt(FixSite site) => !_leavesReportedEmptyBlock(site);

/// Whether the comment at [site] stands in a block that holds no statement
/// and that an SDK lint the presets switch on reports where it holds no
/// comment either: the body of a catch clause, which `empty_catches`
/// reports unless its exception parameter is `_`, and the body of a
/// constructor, which `empty_constructor_bodies` reports. Whether another
/// comment would stay in the block is not looked at: the fixes of every
/// violation in it are applied in one pass.
bool _leavesReportedEmptyBlock(FixSite site) {
  final block = site.unit.unit.nodeCovering(
    offset: site.offset,
    length: site.length,
  );
  if (block is! Block || block.statements.isNotEmpty) return false;
  return switch (block.parent) {
    CatchClause(:final body, :final exceptionParameter) =>
      body == block && exceptionParameter?.name.lexeme != _wildcard,
    BlockFunctionBody(parent: ConstructorDeclaration()) => true,
    _ => false,
  };
}

const _wildcard = '_';

void _delete(FixSite site, DartFileEditBuilder builder) {
  final range = deletedRange(site);
  if (range == null) return;
  final text = site.unit.content;
  if (_emptiedBraces(site.unit.unit, text, range) case final inside?) {
    builder.addDeletion(inside);
  } else if (_wouldJoin(text, range)) {
    builder.addSimpleReplacement(range, ' ');
  } else {
    builder.addDeletion(range);
  }
}

/// The inside of a pair of braces of [text] whose only content, apart from
/// white space, is what the fix deletes at [range]: a block, a class body,
/// a collection literal. Deleting all of it leaves `{}`, as the formatter
/// writes an empty pair, where deleting [range] alone would leave the line
/// breaks between them. `null` where something else stands between the
/// braces, or where a brace is no token of [unit], such as one in a string.
SourceRange? _emptiedBraces(
  CompilationUnit unit,
  String text,
  SourceRange range,
) {
  final open = _spaceStartBefore(text, range.offset);
  final close = _spaceEndAfter(text, range.end);
  if (open == 0 || close == text.length) return null;
  final brace = _tokenEndingAt(unit, close);
  return brace?.type == TokenType.CLOSE_CURLY_BRACKET &&
          brace?.previous?.type == TokenType.OPEN_CURLY_BRACKET &&
          brace?.previous?.end == open
      ? SourceRange(open, close - open)
      : null;
}

/// Where the white space of [text] starts that ends at [offset].
int _spaceStartBefore(String text, int offset) {
  var start = offset;
  while (start > 0 && _isSpace(text[start - 1])) {
    start--;
  }
  return start;
}

/// Where the white space of [text] ends that starts at [offset].
int _spaceEndAfter(String text, int offset) {
  var end = offset;
  while (end < text.length && _isSpace(text[end])) {
    end++;
  }
  return end;
}

bool _isSpace(String character) => character.trim().isEmpty;

/// The token of [unit] at [offset] that is the last token of a node, or
/// `null` where there is none.
Token? _tokenEndingAt(CompilationUnit unit, int offset) {
  for (
    var node = unit.nodeCovering(offset: offset, length: 1);
    node != null;
    node = node.parent
  ) {
    if (node.endToken.offset == offset) return node.endToken;
  }
  return null;
}

/// Whether deleting [range] from [text] would join the characters on its
/// two sides into one token, or into a token they were not, so that the
/// code would change: two characters of a name, a keyword or a number
/// (`int/*…*/y`), a name and a quote that would make it a raw string, two
/// quotes, two characters of operators (`-/*…*/-a`, which would become
/// `--a`), and a digit beside a dot. Two characters that stay two tokens
/// side by side, such as a name and an operator (`a/*…*/-1`), are not
/// joined. The fix then writes one space in place of the range.
bool _wouldJoin(String text, SourceRange range) {
  if (range.offset == 0 || range.end >= text.length) return false;
  final left = text[range.offset - 1];
  final right = text[range.end];
  return _joinAsWord(left, right) ||
      _joinAsOperator(left, right) ||
      _joinAsNumber(left, right);
}

/// Whether [left] and [right] would join into a name, a keyword, a number
/// or a raw string, or two quotes into another string.
bool _joinAsWord(String left, String right) =>
    _isWordCharacter(left) &&
        (_isWordCharacter(right) || _quotes.contains(right)) ||
    _quotes.contains(left) && _quotes.contains(right);

/// Whether [left] and [right] would join into an operator they were not,
/// or into the start of a comment.
bool _joinAsOperator(String left, String right) =>
    _operatorCharacters.contains(left) && _operatorCharacters.contains(right);

/// Whether a digit and a dot would join into a number.
bool _joinAsNumber(String left, String right) =>
    _isDigit(left) && right == '.' || left == '.' && _isDigit(right);

bool _isWordCharacter(String character) => _wordCharacter.hasMatch(character);

bool _isDigit(String character) => _digit.hasMatch(character);

final _wordCharacter = RegExp(r'[A-Za-z0-9_$]');
final _digit = RegExp('[0-9]');
const _quotes = '\'"';
const _operatorCharacters = '!%&*+-./:<=>?^|~';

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
