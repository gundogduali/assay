import 'package:analyzer/source/line_info.dart';

/// The length of the file whose text is [content]: the number of its lines.
///
/// Every line counts, a blank line and a comment like any other. The line
/// terminator at the end of the last line starts no further line, so an
/// empty file has length 0.
int fileLengthOf(String content) {
  final lineInfo = LineInfo.fromContent(content);
  final lastLineStart = lineInfo.getOffsetOfLine(lineInfo.lineCount - 1);
  return lastLineStart == content.length
      ? lineInfo.lineCount - 1
      : lineInfo.lineCount;
}
