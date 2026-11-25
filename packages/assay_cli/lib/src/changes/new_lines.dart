import 'package:assay_cli/src/changes/changed_files_source.dart';
import 'package:assay_cli/src/changes/line_diff.dart';
import 'package:meta/meta.dart';

/// The new lines of a changed file: the lines of its text now that its
/// before-state does not hold, by a line diff of the two. They say which
/// lines the change wrote, for what is measured of them, such as the
/// coverage of the new lines; a violation is judged in the whole file all
/// the same.
@immutable
sealed class NewLines {
  const NewLines();

  /// Whether the line [line] of the text now, counted from one, is new.
  bool contains(int line);
}

/// Every line of the file is new: it did not exist before the change, or
/// what it held then is not known. That over-reports and never
/// under-reports.
final class AllLinesNew extends NewLines {
  /// Creates the new lines of a file whose every line is new.
  const AllLinesNew();

  @override
  bool contains(int line) => true;

  @override
  bool operator ==(Object other) => other is AllLinesNew;

  @override
  int get hashCode => (AllLinesNew).hashCode;

  @override
  String toString() => 'AllLinesNew()';
}

/// The [lines] of the file are new, and no other: those that the line diff
/// of the file and its before-text marks inserted.
final class SomeLinesNew extends NewLines {
  /// Creates the new lines [lines], each by its number in the text now,
  /// counted from one.
  SomeLinesNew(Iterable<int> lines) : lines = Set.unmodifiable(lines);

  /// The numbers of the new lines in the text now, counted from one.
  final Set<int> lines;

  @override
  bool contains(int line) => lines.contains(line);

  @override
  bool operator ==(Object other) =>
      other is SomeLinesNew &&
      other.lines.length == lines.length &&
      other.lines.containsAll(lines);

  @override
  int get hashCode => Object.hashAllUnordered(lines);

  @override
  String toString() => 'SomeLinesNew({${(lines.toList()..sort()).join(', ')}})';
}

/// The new lines of a changed file that holds [now] and whose before-state
/// is [before].
///
/// Against a before-text, they are the lines of [now] that a line diff of
/// the two marks inserted (see [insertedLines]): a changed line is new, and
/// so is each line of a block that moved, at its new place; a line the
/// change did not touch is not, wherever it went. A line ends at a line
/// break of the three kinds the analyzer counts lines by, `\r\n`, `\n` and
/// `\r`, and the break is no part of it: a file whose line breaks alone
/// changed holds no new line, and neither does one whose last line only
/// gained or lost the break after it.
///
/// A file that did not exist before the change, and one whose before-state
/// is not known or could not be read, has every line new.
NewLines newLinesOf({required BeforeState before, required String now}) =>
    switch (before) {
      BeforeText(:final text) => SomeLinesNew([
        for (final position in insertedLines(_linesOf(text), _linesOf(now)))
          position + 1,
      ]),
      NoBeforeState() ||
      UnknownBeforeState() ||
      UnreadableBeforeState() => const AllLinesNew(),
    };

/// The lines of [text], without their line breaks. A line break at the end
/// of the text starts no line.
List<String> _linesOf(String text) {
  final lines = text.split(_lineBreak);
  if (lines.last.isEmpty) lines.removeLast();
  return lines;
}

final _lineBreak = RegExp('\r\n|\r|\n');
