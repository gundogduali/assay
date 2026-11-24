/// The range a violation covers, found by the text it covers, for the rule
/// tests that would otherwise count lines and columns by hand.
library;

import 'package:assay/assay.dart';

/// The range of the [occurrence]th appearance, counted from zero, of
/// [text] in [source]. Lines and columns are one-based, and the end is the
/// position directly after the last character, as a violation has them.
///
/// Where [inside] is given, the range is that of the first appearance of
/// [text] within the [occurrence]th appearance of [inside].
///
/// Throws a [StateError] when [source] holds what is looked for fewer
/// times.
ViolationRange rangeOfText(
  String source,
  String text, {
  int occurrence = 0,
  String? inside,
}) {
  final around = inside ?? text;
  var offset = -1;
  for (var seen = 0; seen <= occurrence; seen++) {
    offset = source.indexOf(around, offset + 1);
    if (offset < 0) {
      throw StateError('"$around" appears fewer than ${occurrence + 1} times');
    }
  }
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
