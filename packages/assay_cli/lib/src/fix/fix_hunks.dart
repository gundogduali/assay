import 'package:analyzer/source/line_info.dart';
import 'package:assay/assay.dart';
import 'package:meta/meta.dart';

/// The lines one edit changes, as a dry run shows them: the lines of the
/// text it touches, and what they become.
@immutable
final class FixHunk {
  /// Creates the hunk that starts on the one-based line [line], in which
  /// the lines [removed] become the lines [added].
  const FixHunk({
    required this.line,
    required this.removed,
    required this.added,
  });

  /// The one-based number of the first line the edit touches.
  final int line;

  /// The lines the edit touches, as the text has them, without their line
  /// breaks.
  final List<String> removed;

  /// What those lines become, without their line breaks. None when the
  /// edit deletes whole lines.
  final List<String> added;
}

/// The hunk of [edit], an edit of [text] whose lines [lines] gives.
///
/// The hunk holds every line of [text] that the edit touches, whole: from
/// the start of the line the edit starts on to the end of the line it ends
/// on, a line it ends at the very start of left out.
FixHunk hunkOf(String text, LineInfo lines, FixEdit edit) {
  final start = lines.getLocation(edit.offset);
  final from = lines.getOffsetOfLine(start.lineNumber - 1);
  final endsLines = edit.length > 0 && text[edit.end - 1] == '\n';
  final lineBreak = text.indexOf('\n', edit.end);
  final to = endsLines
      ? edit.end
      : (lineBreak < 0 ? text.length : lineBreak + 1);
  return FixHunk(
    line: start.lineNumber,
    removed: _linesOf(text.substring(from, to)),
    added: _linesOf(
      '${text.substring(from, edit.offset)}${edit.replacement}'
      '${text.substring(edit.end, to)}',
    ),
  );
}

/// The lines of [text] without their line breaks; none for the empty
/// text, and no empty line after a line break that ends it.
List<String> _linesOf(String text) {
  if (text.isEmpty) return const [];
  final lines = text.split('\n');
  if (text.endsWith('\n')) lines.removeLast();
  return [
    for (final line in lines)
      if (line.endsWith('\r')) line.substring(0, line.length - 1) else line,
  ];
}
