import 'dart:io';

import 'package:args/command_runner.dart';
import 'package:assay/assay.dart';
import 'package:assay_cli/src/agent_adapters/agent_adapter.dart';
import 'package:assay_cli/src/agent_adapters/agents.dart';
import 'package:assay_cli/src/changes/git_changed_files.dart';
import 'package:assay_cli/src/commands/baseline_command.dart';
import 'package:assay_cli/src/commands/check_command.dart';
import 'package:assay_cli/src/commands/config_command.dart';
import 'package:assay_cli/src/commands/environment.dart';
import 'package:assay_cli/src/commands/exit_codes.dart';
import 'package:assay_cli/src/commands/gate_command.dart';
import 'package:assay_cli/src/commands/init_command.dart';
import 'package:assay_cli/src/commands/ledger_command.dart';
import 'package:assay_cli/src/commands/session_command.dart';
import 'package:assay_cli/src/gate/gate.dart';
import 'package:assay_cli/src/gate/person_notice.dart';
import 'package:assay_cli/src/second_engine/second_engine.dart';

/// Runs the command-line program with [arguments] and returns its exit code.
///
/// [workingDirectory] is the directory the program runs in, which is the
/// project root. The program writes to [out] and [err]; [outIsTerminal] says
/// whether [out] is a terminal that shows colour, and [noColour] whether the
/// environment variable `NO_COLOR` asks for no colour. [rules] are the rules
/// it judges with: assay's rule registry unless given. [now] gives the
/// moment a growth record of the baseline is dated with, and a session is
/// first observed at: the clock of the machine unless given. [git] is how
/// git is run, and [readInput] reads standard input to its end, which a
/// command does that a hook of an agent starts: the standard input of the
/// program unless given. [secondEngine] makes the second engine of the
/// gate for the rules it is given: the standard analysis command with its
/// time limit unless given.
///
/// The exit code is the one of the command. It is 2 when the program was
/// used wrongly and 3 when it could not run. Started by a hook of an agent,
/// which is when [arguments] name the agent, it is 3 when the program was
/// used wrongly as well, and standard error says so in one line; but the
/// turn-end hook of an agent assay has an agent adapter for answers as
/// that adapter answers when the gate could not run.
Future<int> runAssay(
  List<String> arguments, {
  required String workingDirectory,
  required StringSink out,
  required StringSink err,
  bool outIsTerminal = false,
  bool noColour = false,
  RuleRegistry? rules,
  DateTime Function()? now,
  GitProgram git = const GitProgram(),
  Future<String> Function() readInput = readStandardInput,
  Map<String, String>? environmentVariables,
  SecondEngine Function(RuleRegistry rules)? secondEngine,
}) async {
  final environment = CommandEnvironment(
    workingDirectory: workingDirectory,
    out: out,
    err: err,
    outIsTerminal: outIsTerminal,
    noColour: noColour,
    rules: rules ?? ruleRegistry,
    now: now ?? DateTime.now,
    git: git,
    readInput: readInput,
    variables: environmentVariables ?? Platform.environment,
    secondEngine: secondEngine,
  );
  try {
    return await _Runner(environment).run(arguments) ?? ExitCodes.pass;
  } on UsageException catch (exception) {
    return _usedWrongly(exception, arguments, out, err);
  } on Object catch (error) {
    err.writeln('assay could not run: $error');
    return ExitCodes.couldNotRun;
  }
}

/// Says on [out] and [err] that the program was used wrongly with
/// [arguments], as [exception] describes it, and returns the exit code.
///
/// A hook of an agent that is wired wrongly could not run, and the turn-end
/// hook of an agent whose protocol is known answers as its adapter does.
int _usedWrongly(
  UsageException exception,
  List<String> arguments,
  StringSink out,
  StringSink err,
) {
  // `init` names an agent as well, to wire its hooks, and no hook starts
  // it: used wrongly, it is a usage error like any other.
  final setsUp = arguments.firstOrNull == InitCommand.commandName;
  if (!namesAnAgent(arguments) || setsUp) {
    err
      ..writeln(exception.message)
      ..writeln()
      ..writeln(exception.usage);
    return ExitCodes.configurationOrUsageError;
  }
  // A hook of an agent that is wired wrongly could not run. It never
  // ends with the exit code of a usage error: to Claude Code a hook
  // that ends with 2 blocks what the agent does, with standard error
  // as the reason, and the usage is no verdict of the gate.
  final adapter = agentAdapterNamedIn(arguments);
  if (adapter == null || arguments.first != Gate.command) {
    err.writeln('assay could not run: ${exception.message}');
    return ExitCodes.couldNotRun;
  }
  // The turn-end hook of an agent whose protocol is known: the
  // person is shown that nothing was judged, as the agent shows it.
  final answer = adapter.couldNotRun(
    couldNotRunNotice(
      exception.message,
      next:
          'correct the command of the turn-end hook, which is `assay '
          '${Gate.command} --$agentOption ${agentNamedIn(arguments)}`.',
    ),
  );
  out.write(answer.out);
  err.write(answer.err);
  return answer.exitCode;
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
    addCommand(InitCommand(_environment));
    addCommand(LedgerCommand(_environment));
    addCommand(SessionCommand(_environment));
  }

  final CommandEnvironment _environment;

  @override
  void printUsage() => _environment.out.writeln(usage);
}
