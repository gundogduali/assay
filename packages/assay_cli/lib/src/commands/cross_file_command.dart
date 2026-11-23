import 'package:assay_cli/src/commands/assay_command.dart';
import 'package:assay_cli/src/cross_file/cross_file_checks.dart';
import 'package:assay_cli/src/engine/engine.dart';
import 'package:assay_cli/src/project/project.dart';

/// `cross-file [checks…]`: runs the cross-file checks that exist, or the
/// named ones, on the whole project, with the reporters of `check`.
///
/// The checks are advisory, so the command exits with 0 whatever they
/// find, and a file that does not compile does not change that. Only a
/// configuration error, under which no check runs, or a usage error ends
/// it with another code, such as a name that is not one of the checks;
/// and a report file that cannot be written. A check that fails while it
/// runs is reported as failed, and the others run all the same.
final class CrossFileCommand extends AssayCommand {
  /// Creates the command.
  CrossFileCommand(super.environment) {
    addReporterOption();
  }

  @override
  String get name => CrossFileChecks.command;

  @override
  String get description => 'Runs the cross-file checks on the whole project.';

  @override
  String get invocation => '${runner?.executableName} $name [checks…]';

  @override
  Future<int> run() async {
    final targets = reportTargets;
    final checks = CrossFileChecks(Engine(rules: environment.rules));
    final named = {...?argResults?.rest};
    for (final unknown in named.difference(checks.names.toSet())) {
      usageException(
        'assay has no cross-file check named `$unknown`. The checks are: '
        "${checks.names.join(', ')}.",
      );
    }
    final project = Project(environment.workingDirectory);
    try {
      versionAgreementWith(project);
      final result = await checks.run(
        project,
        project.readConfiguration(environment.rules),
        only: named,
      );
      return writeReports(result, targets, project);
    } finally {
      await project.dispose();
    }
  }
}
