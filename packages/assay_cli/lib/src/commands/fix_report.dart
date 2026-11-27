import 'package:analyzer/source/line_info.dart';
import 'package:assay_cli/src/fix/fix_hunks.dart';
import 'package:assay_cli/src/fix/fix_plan.dart';
import 'package:assay_cli/src/fix/fix_writing.dart';
import 'package:assay_cli/src/fix/fixed_text.dart';
import 'package:assay_cli/src/reporters/console_box.dart';
import 'package:assay_cli/src/reporters/console_page.dart';
import 'package:assay_cli/src/reporters/console_result_head.dart';
import 'package:assay_cli/src/reporters/console_spans.dart';
import 'package:assay_cli/src/reporters/console_style.dart';
import 'package:assay_cli/src/reporters/console_table.dart';
import 'package:assay_cli/src/result/result_violation.dart';

/// What `assay fix` prints, in titled boxes of one width: the head that
/// every report of a command starts with, then file by file what the
/// fixes did, or with `--dry-run` would do, and a last box with the
/// counts.
final class FixReport {
  /// Creates the report drawn on [page].
  const FixReport(this.page);

  /// What the report is drawn on: its style and its width.
  final ConsolePage page;

  /// The style the report is printed in.
  ConsoleStyle get style => page.style;

  /// The report of a dry run of [plan]: each fix with the lines it changes,
  /// as they are and as they would be.
  String dryRun(FixPlan plan) {
    final fixed = [for (final file in plan.files) ...file.fixed.applied];
    final files = plan.files.where((file) => file.changes).length;
    return page.drawn([
      ResultHead(style).box(plan.judged),
      if (plan.files.isNotEmpty)
        ConsoleBox('To fix', [
          _table([
            for (final (index, file) in plan.files.indexed) ...[
              if (index > 0) const GapRow(),
              _fileRow(
                file.file,
                file.changes
                    ? '${file.fixed.applied.length} to fix'
                    : 'no change',
              ),
              for (final fix in file.fixed.applied) ..._withLines(fix, file),
              ..._notApplied(file),
            ],
          ]),
        ], right: '${fixed.length} in ${ConsoleStyle.count(files, 'file')}'),
      ConsoleBox('Dry run', [
        BoxText.of(
          fixed.isEmpty
              ? 'Nothing to fix. Nothing was written.'
              : 'Would fix ${_counted(fixed.length, files)}. Nothing was '
                    'written.',
        ),
        ?_leftOver(plan.files),
      ]),
    ]);
  }

  /// The report of the run of [plan] that [written] says the outcome of.
  String run(FixPlan plan, List<WrittenFile> written) {
    final done = [
      for (final file in written)
        if (file.outcome == FileOutcome.written) file,
    ];
    final fixed = [for (final file in done) ...file.fixes.fixed.applied];
    return page.drawn([
      ResultHead(style).box(plan.judged),
      if (written.isNotEmpty)
        ConsoleBox(
          'Fixed',
          [
            _table([
              for (final (index, file) in written.indexed) ...[
                if (index > 0) const GapRow(),
                _fileRow(file.fixes.file, _labelOf(file)),
                ..._outcomeOf(file),
                ..._notApplied(file.fixes),
              ],
            ]),
          ],
          right:
              '${fixed.length} in ${ConsoleStyle.count(done.length, 'file')}',
        ),
      _done(written, done, fixed.length),
    ]);
  }

  /// The last box of a run that did with each file what [written] says,
  /// and wrote [done], with [fixed] fixes in them: done, and in order
  /// unless a file fails the run.
  ConsoleBox _done(
    List<WrittenFile> written,
    List<WrittenFile> done,
    int fixed,
  ) {
    final fails = written.any((file) => file.outcome.failsTheRun);
    return ConsoleBox(
      '${fails ? style.failMark : style.passMark} Done',
      [
        BoxText.of(
          fixed == 0
              ? 'Nothing was fixed.'
              : 'Fixed ${_counted(fixed, done.length)}.',
        ),
        ?_leftOver([for (final file in done) file.fixes]),
      ],
      tone: fails ? BoxTone.failing : BoxTone.inOrder,
    );
  }

  /// The row that says how many fixes of [files] were left for the next
  /// run, or `null` when none was.
  BoxText? _leftOver(Iterable<FileFixes> files) {
    final count = files.fold(
      0,
      (sum, file) => sum + file.fixed.leftOver.length,
    );
    if (count == 0) return null;
    return BoxText([
      Span(style.arrow),
      Span(
        'Next: run `assay fix` again for the '
        '${count == 1 ? 'fix' : '$count fixes'} left for the next run.',
      ),
    ], hanging: style.arrow.length + 1);
  }

  /// The table of [rows]: of each fix its mark, its place, its rule and
  /// what it does, under the file it is in.
  static ConsoleTable _table(List<TableRow> rows) => ConsoleTable(const [
    TableColumn(''),
    TableColumn('Line'),
    TableColumn('Rule'),
    TableColumn('Fix', flexible: true),
  ], rows);

  /// The index of the column of the rule, under which the lines of a fix
  /// stand.
  static const _rule = 2;

  /// The sub-heading of [file], with what became of it, [label].
  TextRow _fileRow(String file, String label) => TextRow([
    Span(file, paint: style.bold),
    Span(label, paint: style.dim, gap: 2),
  ]);

  String _labelOf(WrittenFile file) => switch (file.outcome) {
    FileOutcome.written => '${file.fixes.fixed.applied.length} fixed',
    FileOutcome.unchanged => 'no change',
    FileOutcome.changedMeanwhile || FileOutcome.notWritten => 'not written',
    FileOutcome.putBack => 'put back',
    FileOutcome.brokenByFix => 'does not compile',
  };

  /// The rows of [file] that say what became of it.
  List<TableRow> _outcomeOf(WrittenFile file) {
    final reason = file.reason ?? '';
    return switch (file.outcome) {
      FileOutcome.written => [
        for (final fix in file.fixes.fixed.applied) _fixRow(fix),
      ],
      FileOutcome.unchanged => const [],
      FileOutcome.changedMeanwhile => _refusal(
        'The file changed on disk after assay judged it, so its fixes were '
        'not written. Run `assay fix` again.',
      ),
      FileOutcome.notWritten => _refusal(
        'The file could not be written: $reason.',
      ),
      FileOutcome.putBack => _refusal(
        'The file did not compile after its fixes ($reason), so it holds '
        'its text from before them again. That is a defect of a fix; fix '
        'these violations by hand.',
      ),
      FileOutcome.brokenByFix => _refusal(
        'The file does not compile after its fixes ($reason), and could '
        'not be put back as it was, because it changed again or could not '
        'be written. Look at it now.',
      ),
    };
  }

  List<TableRow> _refusal(String text) => [
    TextRow([
      Span(style.failMark, paint: style.red),
      Span(text, gap: 2),
    ], hanging: _markColumns),
  ];

  /// The columns of the mark of a row and the gap behind it.
  static const _markColumns = 3;

  /// The row of [fix]: its mark, its place, its rule and what it does.
  CellRow _fixRow(ProposedFix fix) => CellRow([
    Span('+', paint: style.green),
    Span(_place(fix.violation)),
    Span(fix.violation.rule),
    Span(fix.description),
  ]);

  /// The row of [fix], and below it the lines of [file] its edits change.
  List<TableRow> _withLines(ProposedFix fix, FileFixes file) {
    final lines = LineInfo.fromContent(file.before);
    return [
      _fixRow(fix),
      for (final edit in fix.edits.reversed)
        ..._hunkRows(hunkOf(file.before, lines, edit)),
    ];
  }

  /// The rows of [hunk]: each line it removes, then each it adds, behind
  /// its number and a bar, as it stands in the file.
  List<TableRow> _hunkRows(FixHunk hunk) {
    final last = hunk.line + hunk.removed.length - 1;
    final width = '$last'.length;
    String numbered(int index) => '${hunk.line + index}'.padLeft(width);
    TextRow row(String sign, Paint paint, int index, String line) => TextRow(
      [
        Span.verbatim('$sign ${numbered(index)} |', paint: paint),
        Span.verbatim(line),
      ],
      under: _rule,
      hanging: width + _besideTheNumber,
    );
    return [
      for (final (index, line) in hunk.removed.indexed)
        row('-', style.red, index, line),
      for (final (index, line) in hunk.added.indexed)
        row('+', style.green, index, line),
    ];
  }

  /// The columns of a line of a hunk beside its number: the sign and a
  /// space before it, and a space, the bar and a space after it.
  static const _besideTheNumber = 5;

  /// The rows of the violations of [file] that have a fix and were not
  /// fixed: those left for the next run, and those whose fix gave nothing.
  List<TableRow> _notApplied(FileFixes file) => [
    for (final fix in file.fixed.leftOver)
      _notice(
        fix.violation,
        'left for the next run: its fix overlaps another fix here',
      ),
    for (final (:violation, :reason) in file.notFixed)
      _notice(violation, reason),
  ];

  CellRow _notice(ResultViolation violation, String reason) => CellRow([
    Span(style.noticeMark, paint: style.yellow),
    Span(_place(violation)),
    Span(violation.rule),
    Span('$reason.'),
  ]);

  static String _place(ResultViolation violation) =>
      '${violation.range.startLine}:${violation.range.startColumn}';

  static String _counted(int violations, int files) =>
      '${ConsoleStyle.count(violations, 'violation')} in '
      '${ConsoleStyle.count(files, 'file')}';
}
