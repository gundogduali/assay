import 'package:args/command_runner.dart';
import 'package:assay_cli/src/commands/environment.dart';

/// A command of the command-line program. Its result is its exit code.
abstract class AssayCommand extends Command<int> {
  /// Creates a command that runs in [environment].
  AssayCommand(this.environment);

  /// What the command is run with.
  final CommandEnvironment environment;

  @override
  void printUsage() => environment.out.writeln(usage);
}
