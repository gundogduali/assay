import 'package:assay_cli/src/reporters/console_box.dart';
import 'package:assay_cli/src/reporters/console_project_files.dart';
import 'package:assay_cli/src/reporters/console_spans.dart';
import 'package:assay_cli/src/reporters/console_style.dart';
import 'package:assay_cli/src/result/asset_report.dart';
import 'package:assay_cli/src/result/checks_run.dart';
import 'package:assay_cli/src/result/cross_file_report.dart';
import 'package:assay_cli/src/result/result.dart';

/// The parts of the console report that only the results of `cross-file`,
/// `assets` and `project-files` have: the checks in place of the rules in
/// the head, the checks that failed and what they did not judge, and below
/// the verdict what the run read and how long it took.
final class ConsoleCrossFile {
  /// Creates the parts, drawn in [style].
  const ConsoleCrossFile(this.style);

  /// The marks and the colour the text is drawn with.
  final ConsoleStyle style;

  /// The number of checks that ran, as a line that counts them names it.
  static String checksRun(ChecksRun report) => ConsoleStyle.count(
    report.namesWith(CrossFileCheckStatus.ran).length,
    'check',
  );

  /// The names of the checks that the configuration switches off.
  static List<String> switchedOff(ChecksRun report) =>
      report.namesWith(CrossFileCheckStatus.off);

  /// The boxes above the verdict: the checks that failed, then why the
  /// checks did not judge some part of the project, each where there is
  /// any.
  List<ConsoleBox> boxesOf(ChecksRun report) => [
    ?failedChecks(report),
    ?notChecked(report),
  ];

  /// The box of why the checks did not judge some part of the project,
  /// one item for each part, or `null` where they judged everywhere.
  ConsoleBox? notChecked(ChecksRun report) {
    final why = report.whyNotChecked;
    if (why.isEmpty) return null;
    return ConsoleBox('Not checked', [
      for (final (index, each) in why.indexed) ...[
        if (index > 0) const BoxGap(),
        BoxText.of(each),
      ],
    ], right: '${why.length}');
  }

  /// The box of the checks that failed while they ran, or `null` when
  /// none did: each by its name, with what it threw.
  ConsoleBox? failedChecks(ChecksRun report) {
    final failed = [
      for (final check in report.checks)
        if (check.status == CrossFileCheckStatus.failed) check,
    ];
    if (failed.isEmpty) return null;
    return ConsoleBox('Checks that failed', [
      for (final (index, check) in failed.indexed) ...[
        if (index > 0) const BoxGap(),
        BoxText([
          Span(style.failMark, paint: style.red),
          Span(check.name, paint: style.bold),
        ]),
        BoxText.of(check.failure ?? '', indent: 2),
      ],
    ], right: '${failed.length}');
  }

  /// The lines below the verdict of [result]: what its run of
  /// whole-project checks read and how long it took, as the kind of its
  /// checks says it; none for a result of any other command. Each is one
  /// sentence, not yet set in a width.
  List<String> belowTheVerdict(AssayResult result) => [
    if (result.crossFile case final report?) took(report),
    if (result.assets case final report?) ...tookForAssets(report),
    if (result.projectFiles case final report?)
      ConsoleProjectFiles.took(report),
  ];

  /// What stands below the verdict: how many files the pass read and how
  /// long the run took.
  static String took(CrossFileReport report) =>
      'The cross-file pass read '
      '${ConsoleStyle.count(report.filesRead, 'Dart file')} and took '
      '${_seconds(report.took)}.';

  /// What stands below the verdict of the asset checks: how many assets the
  /// inventory holds and how long the run took, then how many Dart files
  /// were read for what they name, and how long that took.
  static List<String> tookForAssets(AssetReport report) => [
    'The asset inventory holds '
        '${ConsoleStyle.count(report.assetsDeclared, 'asset')}, and the run '
        'took ${_seconds(report.took)}.',
    if (report.filesRead == 0)
      'No Dart file was read for what it names.'
    else
      'Reading ${ConsoleStyle.count(report.filesRead, 'Dart file')} for what '
          '${report.filesRead == 1 ? 'it names' : 'they name'} took '
          '${_seconds(report.passTook)}.',
  ];

  static String _seconds(Duration took) =>
      '${(took.inMilliseconds / Duration.millisecondsPerSecond).toStringAsFixed(1)} s';
}
