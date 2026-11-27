import 'package:assay_cli/src/reporters/console_spans.dart';
import 'package:assay_cli/src/reporters/console_style.dart';
import 'package:assay_cli/src/reporters/console_table.dart';

/// What `init` did with one file.
enum InitOutcome {
  /// The file was not there and is now.
  created('created'),

  /// The file was written with something added.
  changed('changed'),

  /// Everything was in the file already.
  unchanged('no change'),

  /// The file was left as it is, because it cannot be merged into safely.
  refused('not changed');

  const InitOutcome(this.label);

  /// The outcome in a word or two, beside the name of the file.
  final String label;
}

/// One thing `init` says of a file.
final class InitLine {
  /// Something that was written into the file.
  const InitLine.added(this.text, {this.code}) : kind = InitLineKind.added;

  /// Something that was in the file already.
  const InitLine.same(this.text) : kind = InitLineKind.same, code = null;

  /// Something the person is to know of the file.
  const InitLine.notice(this.text) : kind = InitLineKind.notice, code = null;

  /// Why the file was left as it is.
  const InitLine.refused(this.text) : kind = InitLineKind.refused, code = null;

  /// What kind of thing is said.
  final InitLineKind kind;

  /// What is said, as a sentence.
  final String text;

  /// A command line that belongs to the sentence, printed below it on a
  /// line of its own, or `null`.
  final String? code;
}

/// What kind of thing `init` says of a file in one line.
enum InitLineKind {
  /// Something that was written.
  added,

  /// Something that was there already.
  same,

  /// Something to know.
  notice,

  /// The reason of a refusal.
  refused,
}

/// What `init` did with one file, as it prints it: the file, the outcome
/// in a word, and below them every change, everything that was there
/// already, and the reason of a refusal.
final class InitFileReport {
  /// Creates the report of [file] with its [outcome] and what is said of
  /// it.
  const InitFileReport(this.file, this.outcome, this.lines);

  /// The report of a file that was left as it is because [reason] holds.
  /// [reason] is a clause that goes on "it was not changed:".
  InitFileReport.refused(String file, String reason)
    : this(file, InitOutcome.refused, [
        InitLine.refused(
          'Left as it is: ${reason.endsWith('.') ? reason : '$reason.'}',
        ),
      ]);

  /// The file, by its path relative to the project root.
  final String file;

  /// What was done with the file.
  final InitOutcome outcome;

  /// What is said of the file, line by line.
  final List<InitLine> lines;

  /// The same report with [line] below its lines.
  InitFileReport withLine(InitLine line) =>
      InitFileReport(file, outcome, [...lines, line]);

  /// The rows of the file in a table of a mark and a text, drawn in
  /// [style]: the file as a sub-heading with its outcome, and below it
  /// every change, everything that was there already, and the reason of a
  /// refusal, each behind its mark, with the command line that belongs to
  /// it below it.
  List<TableRow> rowsIn(ConsoleStyle style) => [
    TextRow([
      Span(file, paint: style.bold),
      Span(outcome.label, paint: style.dim, gap: 2),
    ]),
    for (final line in lines) ...[
      CellRow([
        switch (line.kind) {
          InitLineKind.added => Span('+', paint: style.green),
          InitLineKind.same => Span('=', paint: style.dim),
          InitLineKind.notice => Span(style.noticeMark, paint: style.yellow),
          InitLineKind.refused => Span(style.failMark, paint: style.red),
        },
        Span(line.text),
      ]),
      if (line.code case final code?)
        TextRow([Span(code)], under: 1, indent: 2),
    ],
  ];
}
