import 'package:analyzer/source/line_info.dart';

/// Where the text of each line of a file starts and ends, without the
/// white space around it: what says whether a comment has its line to
/// itself.
///
/// A line is read once, the first time something on it is asked about.
/// Asking of every comment of a line therefore reads the line once, and
/// not once for each comment: a line of thousands of comments costs its
/// length, and not its length for each of them.
final class LineEdges {
  /// Creates the edges of the lines of the file whose text is [_content]
  /// and whose lines start where [_lines] says.
  LineEdges(this._lines, this._content);

  final LineInfo _lines;
  final String _content;

  /// By its one-based number, each line that was read: where its first
  /// character that is no white space stands, and where its last one ends.
  final Map<int, ({int textStart, int textEnd})> _read = {};

  /// Whether nothing but white space stands before [offset] on its line.
  bool nothingBefore(int offset) => offset <= _edgesAt(offset).textStart;

  /// Whether nothing but white space stands on its line from [offset] on.
  bool nothingFrom(int offset) => _edgesAt(offset).textEnd <= offset;

  ({int textStart, int textEnd}) _edgesAt(int offset) {
    final line = _lines.getLocation(offset).lineNumber;
    return _read[line] ??= _edgesOf(line);
  }

  /// The edges of the line with the one-based number [line]. A line of
  /// white space only has its text start where the line ends, and end
  /// where the line starts.
  ({int textStart, int textEnd}) _edgesOf(int line) {
    final start = _lines.getOffsetOfLine(line - 1);
    final end = line < _lines.lineCount
        ? _lines.getOffsetOfLine(line)
        : _content.length;
    final text = _content.substring(start, end);
    return (
      textStart: end - text.trimLeft().length,
      textEnd: start + text.trimRight().length,
    );
  }
}
