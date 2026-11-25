import 'package:meta/meta.dart';

/// The kind of a coverage-ignore comment, by the word after
/// `coverage:ignore-`.
enum CoverageIgnoreKind {
  /// `// coverage:ignore-line`: takes its own line out of the count.
  line,

  /// `// coverage:ignore-start`: starts a region that the next end closes.
  start,

  /// `// coverage:ignore-end`: ends the region of the start before it.
  end,

  /// `// coverage:ignore-file`: takes every line of the file out.
  file,
}

/// A coverage-ignore comment: a comment that takes lines of a file out of
/// the coverage count, as the `coverage` package honours it when it writes
/// a report.
///
/// The grammar is that package's. The comment is `//` and, after any
/// spaces, `coverage:ignore-` and the word of its kind, with nothing after
/// it to the end of the line but letters, digits, underscores and spaces:
/// `// coverage:ignore-line because it only logs` is one, and
/// `// coverage:ignore-line, because` is not; neither is a block comment,
/// nor one in other letters. The package reads each line as text and not
/// as code, so the text of a string that reads so is one as well, and a
/// doc comment is one where its last two slashes start it.
@immutable
final class CoverageIgnore {
  /// Creates the comment of [kind] at [line] and [column] that takes the
  /// lines [takesOut] out of the count.
  const CoverageIgnore({
    required this.kind,
    required this.line,
    required this.column,
    required this.takesOut,
  });

  /// What the comment does.
  final CoverageIgnoreKind kind;

  /// The line of the comment, counted from one.
  final int line;

  /// The column the two slashes that start the comment are at, counted from
  /// one.
  final int column;

  /// The lines the comment takes out of the count, from the first to the
  /// last, both included; `null` when it takes out none.
  ///
  /// A comment of one line takes out its own line. A start takes out every
  /// line from its own to the line of the end that closes it, those of the
  /// two comments included; a start that no end closes takes out none, and
  /// neither does an end, whose lines are those of its start. A start that
  /// another start follows before an end is closed by no end: the region
  /// begins at the second. A comment for the whole file takes out every
  /// line of it, wherever in the file it is.
  ///
  /// The `coverage` package refuses a file with a start that no end closes
  /// or an end without a start, and writes no report then; assay takes out
  /// nothing for either, so that a broken comment never raises the share.
  final ({int first, int last})? takesOut;

  CoverageIgnore _closedAt(int last) => CoverageIgnore(
    kind: kind,
    line: line,
    column: column,
    takesOut: (first: line, last: last),
  );

  @override
  bool operator ==(Object other) =>
      other is CoverageIgnore &&
      other.kind == kind &&
      other.line == line &&
      other.column == column &&
      other.takesOut == takesOut;

  @override
  int get hashCode => Object.hash(kind, line, column, takesOut);

  @override
  String toString() => 'coverage:ignore-${kind.name} at $line:$column';
}

/// The coverage-ignore comments in the Dart source text [source], in the
/// order of their lines.
///
/// A line ends at a line break of the three kinds the analyzer counts lines
/// by, `\r\n`, `\n` and `\r`. A text without the words `coverage:ignore`
/// is not looked through.
List<CoverageIgnore> coverageIgnoresOf(String source) {
  if (!source.contains(_words)) return const [];
  final lines = sourceLinesOf(source);
  final found = <CoverageIgnore>[];
  // The place in [found] of the start that no end has closed yet.
  int? open;
  for (final (index, text) in lines.indexed) {
    final ignore = _ignoreAt(text, line: index + 1, lineCount: lines.length);
    if (ignore == null) continue;
    if (ignore.kind == CoverageIgnoreKind.end && open != null) {
      found[open] = found[open]._closedAt(ignore.line);
      open = null;
    } else if (ignore.kind == CoverageIgnoreKind.start) {
      open = found.length;
    }
    found.add(ignore);
  }
  return found;
}

/// The lines of the Dart source text [source], each without its line
/// break, as [coverageIgnoresOf] counts them: a line ends at `\r\n`, `\n`
/// or `\r`, and a break at the end of the text starts no line.
List<String> sourceLinesOf(String source) {
  final lines = source.split(_lineBreak);
  if (lines.last.isEmpty) lines.removeLast();
  return lines;
}

/// The coverage-ignore comment on the line [line], which holds [text], of
/// a file of [lineCount] lines, or `null` when it holds none. A start takes
/// out no line yet: the end that closes it gives its lines.
CoverageIgnore? _ignoreAt(
  String text, {
  required int line,
  required int lineCount,
}) {
  final match = _comment.firstMatch(text);
  final kind = _kinds[match?[1]];
  if (match == null || kind == null) return null;
  return CoverageIgnore(
    kind: kind,
    line: line,
    column: match.start + 1,
    takesOut: switch (kind) {
      CoverageIgnoreKind.line => (first: line, last: line),
      CoverageIgnoreKind.file => (first: 1, last: lineCount),
      CoverageIgnoreKind.start || CoverageIgnoreKind.end => null,
    },
  );
}

/// Each kind of comment by the word after `coverage:ignore-`.
final Map<String, CoverageIgnoreKind> _kinds = {
  for (final kind in CoverageIgnoreKind.values) kind.name: kind,
};

/// The lines that [ignores], the coverage-ignore comments of one file,
/// take out of the coverage count together.
Set<int> linesTakenOut(Iterable<CoverageIgnore> ignores) => {
  for (final ignore in ignores)
    if (ignore.takesOut case (:final first, :final last))
      for (var line = first; line <= last; line++) line,
};

/// The words every coverage-ignore comment holds.
const _words = 'coverage:ignore';

/// A coverage-ignore comment of any kind, with what may follow it to the
/// end of the line.
final _comment = RegExp(r'//\s*coverage:ignore-(line|start|end|file)[\w\s]*$');

/// A line break of the three kinds the analyzer counts lines by.
final _lineBreak = RegExp('\r\n|\r|\n');
