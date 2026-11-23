import 'package:assay_cli/src/commands/assay_command.dart';
import 'package:assay_cli/src/engine/engine.dart';
import 'package:assay_cli/src/metrics/metric_collection.dart';
import 'package:assay_cli/src/project/project.dart';

/// `metrics [paths…]`: the metric report of the project, or of the given
/// paths: every metric value by file, class and function, with the limits
/// in effect and a summary of each metric.
///
/// It judges nothing. A metric over its limit is a violation of the
/// matching limit rule, and belongs to `check` and the gate: here it is
/// marked, and the command exits with 0 all the same. Only a configuration
/// error, under which nothing is measured, or a usage error ends it with
/// another code, and a report file that cannot be written.
final class MetricsCommand extends AssayCommand {
  /// Creates the command.
  MetricsCommand(super.environment) {
    addReporterOption(only: const {'console', 'json', 'html'});
  }

  @override
  String get name => MetricCollection.command;

  @override
  String get description =>
      'Prints the metric report of the project, or of the given paths.';

  @override
  String get invocation => '${runner?.executableName} $name [paths…]';

  @override
  Future<int> run() async {
    final targets = reportTargets;
    final project = Project(environment.workingDirectory);
    try {
      versionAgreementWith(project);
      final paths = [
        for (final path in argResults?.rest ?? const <String>[])
          _pathOf(path, project),
      ];
      final result = await MetricCollection(Engine(rules: environment.rules))
          .collect(
            project,
            project.readConfiguration(environment.rules),
            paths: paths,
          );
      return writeReports(result, targets, project);
    } finally {
      await project.dispose();
    }
  }

  /// The absolute path of [path], a path the command was given.
  String _pathOf(String path, Project project) {
    final absolute = project.absolutePath(path);
    if (!project.contains(absolute)) {
      usageException('The path `$path` is outside the project.');
    }
    if (!project.exists(absolute)) {
      usageException('There is no file or directory at `$path`.');
    }
    return absolute;
  }
}
