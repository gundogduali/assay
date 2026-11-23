import 'dart:math';

import 'package:analyzer/source/line_info.dart';
import 'package:assay_cli/src/fix/fix_hunks.dart';
import 'package:assay_cli/src/fix/fix_plan.dart';
import 'package:assay_cli/src/fix/fix_writing.dart';
import 'package:assay_cli/src/fix/fixed_text.dart';
import 'package:assay_cli/src/reporters/console_reporter.dart';
import 'package:assay_cli/src/reporters/console_style.dart';
import 'package:assay_cli/src/result/result_violation.dart';

/// What `assay fix` prints: the line that heads every report of a command,
/// then file by file what the fixes did, or with `--dry-run` would do, and
/// a last line with the counts.
final class FixReport {
  /// Creates the report in [style].
  const FixReport(this.style);

  /// The style the report is printed in.
  final ConsoleStyle style;

  /// The column in which the chip of a file stands.
  static const _chipColumn = 41;

  /// The report of a dry run of [plan]: each fix with the lines it changes,
  /// as they are and as they would be.
  String dryRun(FixPlan plan) {
    final fixed = [for (final file in plan.files) ...file.fixed.applied];
    final files = plan.files.where((file) => file.changes).length;
    return [
      _head(plan),
      for (final file in plan.files)
        _block(
          file,
          file.changes ? '${file.fixed.applied.length} to fix' : 'no change',
          [
            for (final fix in file.fixed.applied) ..._withLines(fix, file),
            ..._notApplied(file),
          ],
        ),
      [
        '${style.bold('Dry run')}  '
            '${fixed.isEmpty ? 'Nothing to fix.' : 'Would fix ${_counted(fixed.length, files)}.'}'
            ' Nothing was written.',
        ?_leftOver(plan.files),
      ].join('\n'),
    ].join('\n\n');
  }

  /// The report of the run of [plan] that [written] says the outcome of.
  String run(FixPlan plan, List<WrittenFile> written) {
    final done = written.where((file) => file.outcome == FileOutcome.written);
    final fixed = [for (final file in done) ...file.fixes.fixed.applied];
    return [
      _head(plan),
      for (final file in written)
        _block(file.fixes, _labelOf(file), [
          ..._outcomeOf(file),
          ..._notApplied(file.fixes),
        ]),
      [
        '${style.bold('Done')}  '
            '${fixed.isEmpty ? 'Nothing was fixed.' : 'Fixed ${_counted(fixed.length, done.length)}.'}',
        ?_leftOver([for (final file in done) file.fixes]),
      ].join('\n'),
    ].join('\n\n');
  }

  /// The line that says how many fixes of [files] were left for the next
  /// run, or `null` when none was.
  String? _leftOver(Iterable<FileFixes> files) {
    final count = files.fold(
      0,
      (sum, file) => sum + file.fixed.leftOver.length,
    );
    if (count == 0) return null;
    return '  Next: run `assay fix` again for the '
        '${count == 1 ? 'fix' : '$count fixes'} left for the next run.';
  }

  String _head(FixPlan plan) => ConsoleReporter(style: style).head(plan.judged);

  String _block(FileFixes file, String chip, List<String> lines) => [
    style.heading(file.file, style.chip(chip), column: _chipColumn),
    ...lines,
  ].join('\n');

  String _labelOf(WrittenFile file) => switch (file.outcome) {
    FileOutcome.written => '${file.fixes.fixed.applied.length} fixed',
    FileOutcome.unchanged => 'no change',
    FileOutcome.changedMeanwhile || FileOutcome.notWritten => 'not written',
    FileOutcome.putBack => 'put back',
    FileOutcome.brokenByFix => 'does not compile',
  };

  /// The lines of [file] that say what became of it.
  List<String> _outcomeOf(WrittenFile file) {
    final applied = file.fixes.fixed.applied;
    final reason = file.reason ?? '';
    return switch (file.outcome) {
      FileOutcome.written => [
        for (final fix in applied) _fixLine(fix, _placeWidth(applied)),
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

  List<String> _refusal(String text) =>
      style.wrapped(text, first: '  ${style.red(style.failMark)} ');

  /// The line of [fix], its place padded to [width] columns.
  String _fixLine(ProposedFix fix, int width) =>
      '  ${style.green('+')} ${_place(fix.violation).padRight(width)}  '
      '${fix.violation.rule}: ${fix.description}';

  /// The line of [fix], and below it the lines of [file] its edits change.
  List<String> _withLines(ProposedFix fix, FileFixes file) {
    final lines = LineInfo.fromContent(file.before);
    return [
      _fixLine(fix, _placeWidth(file.fixed.applied)),
      for (final edit in fix.edits.reversed)
        ..._hunkLines(hunkOf(file.before, lines, edit)),
    ];
  }

  List<String> _hunkLines(FixHunk hunk) {
    final last = hunk.line + hunk.removed.length - 1;
    final width = '$last'.length;
    String numbered(int index) => '${hunk.line + index}'.padLeft(width);
    return [
      for (final (index, line) in hunk.removed.indexed)
        '      ${style.red('- ${numbered(index)} |')}${_shownLine(line)}',
      for (final (index, line) in hunk.added.indexed)
        '      ${style.green('+ ${numbered(index)} |')}${_shownLine(line)}',
    ];
  }

  /// [line], a line of a file, as a hunk shows it after its bar: behind a
  /// space, and nothing for an empty line.
  static String _shownLine(String line) =>
      line.isEmpty ? '' : ' ${ConsoleStyle.shown(line)}';

  /// The lines of the violations of [file] that have a fix and were not
  /// fixed: those left for the next run, and those whose fix gave nothing.
  List<String> _notApplied(FileFixes file) => [
    for (final fix in file.fixed.leftOver)
      ..._notice(
        fix.violation,
        'left for the next run: its fix overlaps another fix here',
      ),
    for (final (:violation, :reason) in file.notFixed)
      ..._notice(violation, reason),
  ];

  List<String> _notice(ResultViolation violation, String reason) =>
      style.wrapped(
        '${_place(violation)}  ${violation.rule}: $reason.',
        first: '  ${style.yellow(style.noticeMark)} ',
      );

  /// How many columns the widest place of [fixes] takes.
  static int _placeWidth(List<ProposedFix> fixes) =>
      fixes.fold(0, (widest, fix) => max(widest, _place(fix.violation).length));

  static String _place(ResultViolation violation) =>
      '${violation.range.startLine}:${violation.range.startColumn}';

  static String _counted(int violations, int files) =>
      '${ConsoleStyle.count(violations, 'violation')} in '
      '${ConsoleStyle.count(files, 'file')}';
}
