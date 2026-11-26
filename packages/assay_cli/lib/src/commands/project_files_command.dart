import 'package:assay_cli/src/commands/assay_command.dart';
import 'package:assay_cli/src/engine/engine.dart';
import 'package:assay_cli/src/project_files/project_file_checks.dart';

/// `project-files [checks…]`: runs the project-file checks that exist, or
/// the named ones, on the files of the project that are no Dart source and
/// that the app ships or is built with, with the reporters of `check`.
///
/// The checks are advisory, so the command exits with 0 whatever they
/// find. Only a configuration error, under which no check runs, or a usage
/// error ends it with another code, such as a name that is not one of the
/// checks; and a report file that cannot be written. A check that fails
/// while it runs is reported as failed, and the others run all the same.
final class ProjectFilesCommand extends AssayCommand {
  /// Creates the command.
  ProjectFilesCommand(super.environment) {
    addReporterOption();
  }

  @override
  String get name => ProjectFileChecks.command;

  @override
  String get description =>
      'Runs the project-file checks on the files the app ships or is built '
      'with.';

  @override
  String get invocation => '$programName $name [checks…]';

  @override
  Future<int> run() {
    final checks = ProjectFileChecks(Engine(rules: environment.rules));
    return runNamedChecks(
      kind: 'project-file check',
      names: checks.names,
      run: checks.run,
    );
  }
}
