import 'package:args/command_runner.dart';
import 'package:assay_cli/src/agent_adapters/agent_adapter.dart';
import 'package:assay_cli/src/agent_adapters/agents.dart';
import 'package:assay_cli/src/commands/environment.dart';
import 'package:assay_cli/src/commands/exit_codes.dart';
import 'package:assay_cli/src/gate/whole_project_pass.dart';
import 'package:assay_cli/src/ledger/configuration_mark.dart';
import 'package:assay_cli/src/ledger/file_touch.dart';
import 'package:assay_cli/src/ledger/ledger_record.dart';
import 'package:assay_cli/src/project/project.dart';
import 'package:assay_cli/src/session/hook_log.dart';
import 'package:assay_cli/src/session/session_observation.dart';

/// `ledger`: the command on the session ledger, `record`.
final class LedgerCommand extends Command<int> {
  /// Creates the command.
  LedgerCommand(this._environment) {
    addSubcommand(_RecordCommand(_environment));
  }

  /// The log of the hook after an edit, relative to the project root, with
  /// forward slashes: one line for each failure of its own.
  static const String log = HookLog.path;

  final CommandEnvironment _environment;

  @override
  String get name => 'ledger';

  @override
  String get description =>
      'Keeps the session ledger: the record of the files an AI coding '
      'agent touched in a session.';

  @override
  void printUsage() => _environment.out.writeln(usage);
}

/// `ledger record`: the lightweight hook after each edit of an agent. It
/// reads the hook input from standard input and records the touch in the
/// session ledger.
///
/// It prints nothing, and once it is started as it is
/// meant to be it always ends with the exit code 0: on malformed input, for
/// a tool it does not know and for a file outside the project it records
/// nothing, and a failure of its own goes to the [LedgerCommand.log]. An
/// agent is never held up by it, and never handed a text by it.
///
/// For a session it is the first to observe it reads the options files of
/// the project as well, for the configuration mark, and runs the
/// cross-file checks on the whole project once, in assay's own engine, for
/// the cross-file mark: such a session was first seen late, and what stands
/// then is not handed over by the gate. Otherwise it analyses nothing, and
/// an options file that cannot be read fails nothing.
final class _RecordCommand extends Command<int> {
  _RecordCommand(this._environment) {
    argParser.addOption(
      agentOption,
      help: 'The agent whose hook input is read from standard input.',
      valueHelp: 'agent',
      allowed: agentAdapters.keys,
    );
  }

  final CommandEnvironment _environment;

  @override
  String get name => 'record';

  @override
  String get description =>
      'Records in the session ledger the file an agent has just edited. '
      'It is the hook after each edit: it reads the hook input from '
      'standard input, prints nothing and exits with 0.';

  @override
  void printUsage() => _environment.out.writeln(usage);

  @override
  Future<int> run() async {
    final adapter = agentAdapters[argResults?.option(agentOption)];
    if (adapter == null) {
      usageException('`ledger record` needs `--$agentOption`.');
    }
    if (argResults?.rest case [final first, ...]) {
      usageException(
        '`ledger record` takes no argument, and was given `$first`.',
      );
    }
    final project = Project(_environment.workingDirectory);
    try {
      final touch = adapter.readFileTouch(await _environment.readInput());
      if (touch == null) return ExitCodes.pass;
      await _record(touch, project);
    } on FormatException catch (exception) {
      _log(exception.message);
    } on Object catch (error) {
      // Whatever fails here fails the hook alone, never the agent's edit.
      _log('$error');
    } finally {
      await project.dispose();
    }
    return ExitCodes.pass;
  }

  /// Records [touch] in the session ledger of [project], once its session
  /// is observed, with its cross-file mark where this is the first hook to
  /// see it.
  Future<void> _record(FileTouch touch, Project project) async {
    final means = ObservationMeans(
      configurationMark: () =>
          ConfigurationMark.taken(project, _environment.rules),
      takeCrossFileMark: () =>
          WholeProjectPass.standingIn(project, _environment.rules),
      isSource: () =>
          project.sourceUnder(project.readConfiguration(_environment.rules)),
      now: _environment.now,
      git: _environment.git,
      onUnreadableBaseline: (failure) => _log(
        'The baseline mark of the session `${touch.session}` says that '
        'the baseline is not known. ${failure.message}',
      ),
    );
    await observeSessionWithCrossFileMark(
      projectRoot: _environment.workingDirectory,
      session: touch.session,
      by: SessionObserver.afterEdit,
      means: means,
    );
    recordFileTouch(
      projectRoot: _environment.workingDirectory,
      touch: touch,
      means: means,
    );
  }

  /// Adds [message] to the log of the hooks, as a failure of this one.
  void _log(String message) => HookLog(
    _environment.workingDirectory,
    now: _environment.now,
  ).add(HookLog.afterEdit, message);
}
