import 'package:args/command_runner.dart';
import 'package:assay_cli/src/agent_adapters/agent_adapter.dart';
import 'package:assay_cli/src/agent_adapters/agents.dart';
import 'package:assay_cli/src/commands/environment.dart';
import 'package:assay_cli/src/commands/exit_codes.dart';
import 'package:assay_cli/src/gate/whole_project_pass.dart';
import 'package:assay_cli/src/ledger/configuration_mark.dart';
import 'package:assay_cli/src/project/project.dart';
import 'package:assay_cli/src/session/hook_log.dart';
import 'package:assay_cli/src/session/housekeeping.dart';
import 'package:assay_cli/src/session/session_observation.dart';

/// `session`: the command on the sessions of an agent, `start`.
final class SessionCommand extends Command<int> {
  /// Creates the command.
  SessionCommand(this._environment) {
    addSubcommand(_StartCommand(_environment));
  }

  final CommandEnvironment _environment;

  @override
  String get name => 'session';

  @override
  String get description =>
      'Keeps what assay knows of a session of an AI coding agent from its '
      'start: the session base, which the gate at turn end judges the '
      'change against.';

  @override
  void printUsage() => _environment.out.writeln(usage);
}

/// `session start`: the hook at session start of an agent. It reads the
/// hook input from standard input and observes the session: the session
/// base is fixed before the session does anything, so that whatever the
/// agent commits in the session is part of the change the gate judges, and
/// the marks are taken, of the baseline and of the configuration, so that
/// what the session changes in either is found; and so is the cross-file
/// mark, the results of the cross-file checks that stand, so that the gate
/// hands over only the dead code the session leaves behind.
///
/// A session the per-session store holds is left as it is, which is how a
/// session that is resumed keeps its session base.
///
/// Once the session is observed the command keeps house: it removes what
/// assay keeps of the sessions that are over, and keeps the log of the
/// hooks within its bound. It is the one command that does, because it
/// runs once in a session and holds nobody up; the hook after an edit and
/// the gate remove nothing. See [keepHouse].
///
/// It analyses nothing but the whole project once, with the cross-file
/// checks in assay's own engine for the cross-file mark, where the session
/// is not observed yet; it prints nothing, and once it is started as it is
/// meant to be it always ends with the exit code 0: on malformed input it
/// observes nothing, and a failure of its own goes to the [HookLog]. It
/// reads the options files of the project for the configuration mark, and
/// one that cannot be read fails nothing. An
/// agent is never held up by it, and never handed a text by it: what a
/// hook at session start prints can become context of the agent.
final class _StartCommand extends Command<int> {
  _StartCommand(this._environment) {
    argParser.addOption(
      agentOption,
      help: 'The agent whose hook input is read from standard input.',
      valueHelp: 'agent',
      allowed: agentAdapters.keys,
    );
  }

  /// The command as a person writes it, and as the log names it.
  static const String _command = HookLog.sessionStart;

  final CommandEnvironment _environment;

  @override
  String get name => 'start';

  @override
  String get description =>
      'Observes the session of an agent that starts, and fixes its session '
      'base. It is the hook at session start: it reads the hook input from '
      'standard input, runs the cross-file checks once for what stands '
      'before the session, prints nothing and exits with 0.';

  @override
  void printUsage() => _environment.out.writeln(usage);

  @override
  Future<int> run() async {
    final adapter = agentAdapters[argResults?.option(agentOption)];
    if (adapter == null) {
      usageException('`$_command` needs `--$agentOption`.');
    }
    if (argResults?.rest case [final first, ...]) {
      usageException('`$_command` takes no argument, and was given `$first`.');
    }
    final log = HookLog(_environment.workingDirectory, now: _environment.now);
    final project = Project(_environment.workingDirectory);
    try {
      await _observe(
        adapter.readSessionStart(await _environment.readInput()),
        project,
        log,
      );
    } on FormatException catch (exception) {
      log.add(_command, exception.message);
    } on Object catch (error) {
      // Whatever fails here fails the hook alone, never the session.
      log.add(_command, '$error');
    } finally {
      await project.dispose();
    }
    return ExitCodes.pass;
  }

  /// Observes the session of [project] that [start] names, and keeps
  /// house among the sessions of the project. What it has to say goes to
  /// [log].
  Future<void> _observe(
    SessionStart start,
    Project project,
    HookLog log,
  ) async {
    await observeSessionWithCrossFileMark(
      projectRoot: _environment.workingDirectory,
      session: start.session,
      by: start.opens
          ? SessionObserver.sessionStart
          : SessionObserver.sessionContinued,
      means: ObservationMeans(
        configurationMark: () =>
            ConfigurationMark.taken(project, _environment.rules),
        takeCrossFileMark: () =>
            WholeProjectPass.standingIn(project, _environment.rules),
        isSource: () =>
            project.sourceUnder(project.readConfiguration(_environment.rules)),
        now: _environment.now,
        git: _environment.git,
        onUnreadableBaseline: (failure) => log.add(
          _command,
          'The baseline mark of the session `${start.session}` says that '
          'the baseline is not known. ${failure.message}',
        ),
      ),
    );
    keepHouse(
      projectRoot: _environment.workingDirectory,
      current: start.session,
      now: _environment.now(),
    );
  }
}
