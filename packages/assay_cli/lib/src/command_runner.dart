import 'package:args/command_runner.dart';
import 'package:assay_cli/src/commands/assets_command.dart';
import 'package:assay_cli/src/commands/baseline_command.dart';
import 'package:assay_cli/src/commands/check_command.dart';
import 'package:assay_cli/src/commands/config_command.dart';
import 'package:assay_cli/src/commands/cross_file_command.dart';
import 'package:assay_cli/src/commands/environment.dart';
import 'package:assay_cli/src/commands/exit_codes.dart';
import 'package:assay_cli/src/commands/fix_command.dart';
import 'package:assay_cli/src/commands/gate_command.dart';
import 'package:assay_cli/src/commands/init_command.dart';
import 'package:assay_cli/src/commands/mark_command.dart';
import 'package:assay_cli/src/commands/metrics_command.dart';
import 'package:assay_cli/src/commands/project_files_command.dart';
import 'package:assay_cli/src/commands/trend_command.dart';
import 'package:assay_cli/src/commands/version_command.dart';

/// Runs the command-line program with [arguments] in [environment] and
/// returns its exit code.
///
/// The exit code is the one of the command. It is 2 when the program was
/// used wrongly and 3 when it could not run.
Future<int> runAssay(
  List<String> arguments,
  CommandEnvironment environment,
) async {
  final CommandEnvironment(:err) = environment;
  try {
    return await _Runner(environment).run(arguments) ?? ExitCodes.pass;
  } on UsageException catch (exception) {
    err
      ..writeln(exception.message)
      ..writeln()
      ..writeln(exception.usage);
    return ExitCodes.configurationOrUsageError;
  } on Object catch (error) {
    err.writeln('assay could not run: $error');
    return ExitCodes.couldNotRun;
  }
}

/// The command-line program: its commands by name. A command is added here.
final class _Runner extends CommandRunner<int> {
  _Runner(this._environment)
    : super(
        'assay',
        'Holds Dart and Flutter code to strict, measurable standards.',
      ) {
    addCommand(CheckCommand(_environment));
    addCommand(GateCommand(_environment));
    addCommand(ConfigCommand(_environment));
    addCommand(BaselineCommand(_environment));
    addCommand(MarkCommand(_environment));
    addCommand(InitCommand(_environment));
    addCommand(FixCommand(_environment));
    addCommand(MetricsCommand(_environment));
    addCommand(TrendCommand(_environment));
    addCommand(CrossFileCommand(_environment));
    addCommand(AssetsCommand(_environment));
    addCommand(ProjectFilesCommand(_environment));
    addCommand(VersionCommand(_environment));
  }

  final CommandEnvironment _environment;

  @override
  void printUsage() => _environment.out.writeln(usage);
}
