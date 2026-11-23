import 'package:assay_cli/src/reporters/console_style.dart';
import 'package:assay_cli/src/result/cross_file_report.dart';

/// The parts of the console report that only the result of `cross-file`
/// has: the checks in place of the rules in the first line, the checks
/// that failed, and below the verdict how long the run took.
final class ConsoleCrossFile {
  /// Creates the parts, drawn in [style].
  const ConsoleCrossFile(this.style);

  /// The marks and the colour the text is drawn with.
  final ConsoleStyle style;

  /// The number of checks that ran, as the first line names it.
  static String checksRun(CrossFileReport report) => ConsoleStyle.count(
    report.namesWith(CrossFileCheckStatus.ran).length,
    'check',
  );

  /// The names of the checks that the configuration switches off.
  static List<String> switchedOff(CrossFileReport report) =>
      report.namesWith(CrossFileCheckStatus.off);

  /// The block of the checks that failed while they ran, or `null` when
  /// none did: each by its name, with what it threw.
  String? failedChecks(CrossFileReport report) {
    final failed = [
      for (final check in report.checks)
        if (check.status == CrossFileCheckStatus.failed) check,
    ];
    if (failed.isEmpty) return null;
    return [
      '${style.bold('Checks that failed')}  ${style.chip('${failed.length}')}',
      for (final check in failed) ...[
        '  ${style.red(style.failMark)} ${ConsoleStyle.shown(check.name)}',
        ...style.wrapped(check.failure ?? '', first: '    '),
      ],
    ].join('\n');
  }

  /// The line below the verdict: how many files the pass read and how long
  /// the run took.
  String took(CrossFileReport report) {
    final seconds = report.took.inMilliseconds / Duration.millisecondsPerSecond;
    return style.dim(
      'The cross-file pass read '
      '${ConsoleStyle.count(report.filesRead, 'Dart file')} and took '
      '${seconds.toStringAsFixed(1)} s.',
    );
  }
}
