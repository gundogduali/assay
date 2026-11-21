import 'package:args/command_runner.dart';
import 'package:assay/assay.dart';
import 'package:assay_cli/src/commands/baseline_command.dart';
import 'package:assay_cli/src/commands/check_command.dart';
import 'package:assay_cli/src/commands/config_command.dart';
import 'package:assay_cli/src/commands/environment.dart';
import 'package:assay_cli/src/commands/exit_codes.dart';

/// Runs the command-line program with [arguments] and returns its exit code.
///
/// [workingDirectory] is the directory the program runs in, which is the
/// project root. The program writes to [out] and [err]; [outIsTerminal] says
/// whether [out] is a terminal that shows colour, and [noColour] whether the
/// environment variable `NO_COLOR` asks for no colour. [rules] are the rules
/// it judges with: assay's rule registry unless given. [now] gives the
/// moment a growth record of the baseline is dated with: the clock of the
/// machine unless given.
///
/// The exit code is the one of the command. It is 2 when the program was
/// used wrongly and 3 when it could not run.
Future<int> runAssay(
  List<String> arguments, {
  required String workingDirectory,
  required StringSink out,
  required StringSink err,
  bool outIsTerminal = false,
  bool noColour = false,
  RuleRegistry? rules,
  DateTime Function()? now,
}) async {
  final environment = CommandEnvironment(
    workingDirectory: workingDirectory,
    out: out,
    err: err,
    outIsTerminal: outIsTerminal,
    noColour: noColour,
    rules: rules ?? ruleRegistry,
    now: now ?? DateTime.now,
  );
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
    addCommand(ConfigCommand(_environment));
    addCommand(BaselineCommand(_environment));
  }

  final CommandEnvironment _environment;

  @override
  void printUsage() => _environment.out.writeln(usage);
}
