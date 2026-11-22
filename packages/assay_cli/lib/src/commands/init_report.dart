import 'package:assay_cli/src/commands/assay_command.dart';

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

  /// The block of the file, in the style of [command].
  String printedIn(AssayCommand command) {
    final style = command.style;
    // Each mark is one character wide, so that the lines below a mark
    // start where its sentence starts, whatever colours the mark.
    String markOf(InitLineKind kind) => switch (kind) {
      InitLineKind.added => style.green('+'),
      InitLineKind.same => style.dim('='),
      InitLineKind.notice => style.yellow(style.noticeMark),
      InitLineKind.refused => style.red('x'),
    };
    return [
      '${style.bold(file)}  ${style.chip(outcome.label)}',
      for (final line in lines) ...[
        ...style.wrapped(
          line.text,
          first: '  ${markOf(line.kind)} ',
          rest: '    ',
        ),
        if (line.code case final code?) '      $code',
      ],
    ].join('\n');
  }
}
