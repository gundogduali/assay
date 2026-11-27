import 'dart:io';

import 'package:assay_cli/src/commands/assay_command.dart';
import 'package:assay_cli/src/commands/exit_codes.dart';
import 'package:assay_cli/src/failure_text.dart';
import 'package:assay_cli/src/reporters/console_page.dart';
import 'package:assay_cli/src/reporters/console_style.dart';
import 'package:assay_cli/src/reporters/report_target.dart';
import 'package:assay_cli/src/trend/trend.dart';
import 'package:assay_cli/src/trend/trend_reading.dart';
import 'package:assay_cli/src/trend/trend_reporter.dart';
import 'package:path/path.dart' as p;

/// `trend <file or directory…>`: how the snapshots that `gate --snapshot`
/// and `metrics --snapshot` wrote moved, from the files and the
/// directories named: one point for each commit, the series of what the
/// points hold, and the events between them. It writes them in the console
/// form, and with `--reporter html:<file>` as a page that needs nothing
/// beside itself.
///
/// It needs no project, no configuration and no packages: it reads the
/// snapshots alone, and judges nothing. The trend is of the package of the
/// latest snapshot; the snapshots of another package, those of a newer
/// version and those that this version cannot read are passed by and
/// counted, and the report names each that cannot be read, so that a store
/// of snapshots that holds such records still shows its trend. It exits
/// with 0 where it read one snapshot at least; with 2 where it was given
/// no path, a path that names nothing or no regular file or directory, or
/// no snapshot is left to show, with the reason; and with 3 where a report
/// file cannot be written, the other reports written all the same.
final class TrendCommand extends AssayCommand {
  /// Creates the command.
  TrendCommand(super.environment) {
    addReporterOption(only: trendReporters.keys.toSet());
  }

  /// The name of the command.
  static const commandName = 'trend';

  @override
  String get name => commandName;

  @override
  String get description =>
      'Shows how the snapshots of a package moved: the points, the series '
      'and the events.';

  @override
  String get invocation => '$programName $name <file or directory…>';

  @override
  Future<int> run() async {
    final targets = reportTargets;
    final paths = argResults?.rest ?? const <String>[];
    if (paths.isEmpty) {
      usageException(
        '`$name` takes the snapshots to read: files that `gate --snapshot` '
        'and `metrics --snapshot` wrote, or the directories they are in.',
      );
    }
    final SnapshotsRead read;
    try {
      read = SnapshotsRead.of(
        paths,
        workingDirectory: environment.workingDirectory,
      ).ofLatestPackage;
    } on TrendReadingException catch (exception) {
      usageException(exception.message);
    }
    if (read.snapshots.isEmpty) usageException(read.noneFoundIn(paths));
    return _write(read.trend, targets);
  }

  /// Writes [trend] with each of [targets] and returns the exit code: 0,
  /// or 3 where a report file cannot be written, which standard error
  /// names with the cause once the other reports are written. A report
  /// file is named by a path absolute or relative to the directory the
  /// command runs in, and the directories above it that do not exist are
  /// created.
  int _write(Trend trend, List<ReportTarget> targets) {
    final failures = <String>[];
    for (final target in targets) {
      final file = target.file;
      final report = _reporterOf(
        target.reporter,
        file == null ? page : const ConsolePage(ConsoleStyle.plain),
      ).report(trend);
      if (file == null) {
        environment.out.writeAsItIs(report);
        continue;
      }
      try {
        File(p.join(environment.workingDirectory, file))
          ..parent.createSync(recursive: true)
          ..writeAsStringSync(report);
      } on FileSystemException catch (exception) {
        failures.add(
          'assay could not write the report to `$file`: '
          '${fileErrorText(exception)}.',
        );
      }
    }
    failures.forEach(environment.err.writeln);
    return failures.isEmpty ? ExitCodes.pass : ExitCodes.couldNotRun;
  }

  /// The reporter of a trend named [name], one the option takes, drawn on
  /// [page].
  static TrendReporter _reporterOf(String name, ConsolePage page) {
    final create = trendReporters[name];
    if (create == null) throw StateError('No trend reporter is `$name`.');
    return create(page);
  }
}
