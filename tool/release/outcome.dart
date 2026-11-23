/// How one release check ended, and how it is printed.
library;

/// How a check ended.
enum Verdict {
  /// The check ran and found nothing wrong.
  passed('passed  '),

  /// The check ran and found something wrong.
  failed('FAILED  '),

  /// The check did not run, because it was told not to.
  skipped('skipped '),

  /// The check did not run here: it starts an analysis server, and the leg
  /// runs it in a step of its own.
  left('left    ');

  const Verdict(this.mark);

  /// The word the line of a check starts with, of one width.
  final String mark;
}

/// How at most the lines of a check are printed below it; the others are
/// counted.
const _shownLines = 20;

/// How one check ended: its name, its verdict, and the lines that say more,
/// what is wrong where it failed.
final class Outcome {
  const Outcome(this.name, this.verdict, [this.lines = const []]);

  /// An outcome of the check [name] that failed where [problems] holds
  /// something, and else passed with [note] on its line.
  factory Outcome.of(String name, List<String> problems, {String? note}) =>
      problems.isEmpty
      ? Outcome(name, Verdict.passed, [?note])
      : Outcome(name, Verdict.failed, problems);

  final String name;
  final Verdict verdict;
  final List<String> lines;

  /// The outcome as a person reads it: one line, and below a check that
  /// failed what is wrong, indented, at most [_shownLines] of it.
  String get text {
    final head = verdict == Verdict.failed || lines.isEmpty
        ? '${verdict.mark}$name'
        : '${verdict.mark}$name: ${lines.first}';
    if (verdict != Verdict.failed) return head;
    final shown = lines.take(_shownLines);
    final more = lines.length - shown.length;
    return [
      head,
      for (final line in shown) '           $line',
      if (more > 0) '           and $more more',
    ].join('\n');
  }
}
