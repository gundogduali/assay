/// The range a violation covers, found by the text it covers, for the rule
/// tests that would otherwise count lines and columns by hand.
library;

import 'package:assay/assay.dart';

/// The range of the first appearance of [text] in [source]. Lines and
/// columns are one-based, and the end is the position directly after the
/// last character, as a violation has them.
///
/// Where [inside] is given, the range is that of the first appearance of
/// [text] within the first appearance of [inside].
///
/// Throws a [StateError] when [source] does not hold what is looked for.
ViolationRange rangeOfText(String source, String text, {String? inside}) {
  final around = inside ?? text;
  var offset = source.indexOf(around);
  if (offset < 0) throw StateError('"$around" does not appear');
  if (inside != null) {
    final within = inside.indexOf(text);
    if (within < 0) throw StateError('"$text" is not in "$inside"');
    offset += within;
  }
  ({int line, int column}) at(int offset) {
    final lines = source.substring(0, offset).split('\n');
    return (line: lines.length, column: lines.last.length + 1);
  }

  final start = at(offset);
  final end = at(offset + text.length);
  return ViolationRange(
    startLine: start.line,
    startColumn: start.column,
    endLine: end.line,
    endColumn: end.column,
  );
}
