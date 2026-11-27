import 'package:assay_cli/src/reporters/console_style.dart';
import 'package:assay_cli/src/result/project_file_report.dart';

/// The part of the console report that only the result of `project-files`
/// has: below the verdict, how many files the checks read and how long the
/// run took. The checks that ran, those that failed and the files the
/// checks could not judge are said as for the other kinds of whole-project
/// checks.
abstract final class ConsoleProjectFiles {
  /// What stands below the verdict of [report]: how many files the checks
  /// read, and how long the run took.
  static String took(ProjectFileReport report) {
    final read = report.filesRead == 0
        ? 'The project-file checks read no file'
        : 'The project-file checks read '
              '${ConsoleStyle.count(report.filesRead, 'file')}';
    final seconds = report.took.inMilliseconds / Duration.millisecondsPerSecond;
    return '$read and took ${seconds.toStringAsFixed(1)} s.';
  }
}
