import 'package:assay_cli/src/commands/assay_command.dart';
import 'package:assay_cli/src/coverage/lcov_report.dart';
import 'package:assay_cli/src/engine/engine.dart';
import 'package:assay_cli/src/engine/opened_file.dart';
import 'package:assay_cli/src/metrics/metric_collection.dart';
import 'package:assay_cli/src/project/project.dart';
import 'package:assay_cli/src/result/result.dart';

/// `metrics [paths…]`: the metric report of the project, or of the given
/// paths: every metric value by file, class and function, with the limits
/// in effect and a summary of each metric.
///
/// With `--coverage <lcov file>` it adds the line coverage of the files
/// under `lib/` by that coverage report, which the project's own tests
/// wrote: assay reads it and runs no test, and reads none it is not given.
/// A report that cannot be read, is not lcov or names no file of the
/// project is a usage error.
///
/// It judges nothing. A metric over its limit is a violation of the
/// matching limit rule, and belongs to `check` and the gate: here it is
/// marked, and the command exits with 0 all the same, as it does whatever
/// the coverage. Only a configuration error, under which nothing is
/// measured, or a usage error ends it with another code, and a report file
/// that cannot be written.
final class MetricsCommand extends AssayCommand {
  /// Creates the command.
  MetricsCommand(super.environment) {
    addReporterOption(only: const {'console', 'json', 'html'});
    argParser.addOption(
      _coverageOption,
      valueHelp: 'lcov file',
      help:
          'A coverage report in the lcov format that the tests of the '
          'project wrote, by a path absolute or relative to the project root: '
          'adds the line coverage of the files under lib/. assay runs no '
          'test.',
    );
  }

  static const _coverageOption = 'coverage';

  @override
  String get name => MetricCollection.command;

  @override
  String get description =>
      'Prints the metric report of the project, or of the given paths.';

  @override
  String get invocation => '$programName $name [paths…]';

  @override
  Future<int> run() async {
    final targets = reportTargets;
    final project = Project(environment.workingDirectory);
    try {
      versionAgreementWith(project);
      final paths = [
        for (final path in argResults?.rest ?? const <String>[])
          pathAskedFor(project, path, usageError: usageException),
      ];
      final AssayResult result;
      try {
        result = await MetricCollection(Engine(rules: environment.rules))
            .collect(
              project,
              project.readConfiguration(environment.rules),
              paths: paths,
              coverageReport: argResults?.option(_coverageOption),
            );
      } on CoverageReportException catch (exception) {
        usageException(exception.message);
      }
      return writeReports(result, targets, project);
    } finally {
      await project.dispose();
    }
  }
}
