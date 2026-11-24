import 'package:args/args.dart';
import 'package:assay_cli/src/agent_adapters/agent_adapter.dart';
import 'package:assay_cli/src/agent_adapters/agents.dart';
import 'package:assay_cli/src/commands/assay_command.dart';
import 'package:assay_cli/src/commands/change_since_options.dart';
import 'package:assay_cli/src/commands/exit_codes.dart';
import 'package:assay_cli/src/gate/gate.dart';
import 'package:assay_cli/src/gate/gate_run.dart';
import 'package:assay_cli/src/gate/person_notice.dart';
import 'package:assay_cli/src/project/project.dart';
import 'package:assay_cli/src/reporters/console_reporter.dart';
import 'package:assay_cli/src/reporters/report_target.dart';
import 'package:assay_cli/src/result/verdict.dart';

/// `gate`: the gate, with both engines.
///
/// With `--scope project`, the default, it judges the whole project
/// against the baseline: the judgement of CI, which says the size of the
/// baseline and how it grew. With `--scope changed` it judges the changed
/// files of a session of an AI coding agent, to which the baseline does
/// not apply, and fails on what the change added to the baseline: the
/// judgement at turn end, which a person runs by hand to see what the
/// agent would be told. Either removes from the baseline file the entries
/// that no longer match. The session is the
/// one `--session` names, and else the most recently observed one. A run
/// by hand starts no session: only the hooks of an agent do, so a session
/// that `--session` names and that is not known is a usage error.
///
/// With `--since <mark file>` or `--base <commit>` in place of a session,
/// `--scope changed` judges the change since a mark that `assay mark`
/// wrote, or since a commit: by hand, in CI, or by whatever keeps a mark
/// of its own. Neither goes with a session, with the other, or with
/// `--agent`. In a project that is in no repository, git cannot say what
/// changed since a mark: `--changes <file>` beside `--since` names the
/// files changed and deleted since, with what each was before, as the
/// list whatever keeps a record of its changes writes.
///
/// It exits with 0 when the gate passes and with 1 when it fails; with 2 on
/// a configuration error, where its result still says that the gate failed,
/// and on a usage error, where it writes no result; and with 3 when assay
/// could not run, which includes a standard analysis command that could not
/// be started or did not end within its time limit, a report that could not
/// be written, and a baseline file from which the entries that no longer
/// match could not be removed.
///
/// With `--full-report <path>` the full report, the console form of the
/// result with nothing cut, is written there in place of the gate's own
/// path under `.dart_tool/assay/reports/`, and the result names it.
///
/// With `--agent` it is the turn-end hook of that agent. It reads the hook
/// input from standard input, judges the changed files of the session the
/// input names, and answers in the protocol of the agent's hooks, through
/// its agent adapter: what it writes and what it exits with is the
/// adapter's to say, and none of the above, also when the gate could not
/// run. Only such a run brings the session's record of what was delivered
/// up to date, and only such a run blocks an agent once in a state and
/// releases it when the gate fails in that state again.
final class GateCommand extends AssayCommand {
  /// Creates the command.
  GateCommand(super.environment) {
    argParser
      ..addOption(
        _scopeOption,
        help: 'What the gate judges.',
        valueHelp: 'scope',
        allowed: [ResultScope.project.key, ResultScope.changed.key],
        allowedHelp: {
          ResultScope.project.key: 'The whole project: the judgement of CI.',
          ResultScope.changed.key:
              'The changed files of a session of an AI coding agent: the '
              'judgement at turn end.',
        },
        defaultsTo: ResultScope.project.key,
      )
      ..addOption(
        _sessionOption,
        help:
            'With `--scope ${ResultScope.changed.key}`: the session whose '
            'changed files are judged, by the identifier the agent gives it: '
            'one that a hook of the agent has started. The most recently '
            'observed session unless given.',
        valueHelp: 'identifier',
      )
      ..addOption(
        agentOption,
        help:
            'The agent whose turn-end hook starts the command: the hook input '
            'is read from standard input, the changed files of its session '
            'are judged, and the agent is answered in the protocol of its '
            'hooks.',
        valueHelp: 'agent',
        allowed: agentAdapters.keys,
      );
    ChangeSinceOptions.addTo(argParser);
    addReporterOption();
    _addFullReportOption(argParser);
  }

  static const _scopeOption = 'scope';

  static const _fullReportOption = 'full-report';

  static void _addFullReportOption(ArgParser parser) => parser.addOption(
    _fullReportOption,
    valueHelp: 'path',
    help:
        'Where the full report is written, by a path absolute or relative to '
        'the project root. Under `.dart_tool/assay/reports/` unless given.',
  );

  static const _sessionOption = 'session';

  @override
  String get name => Gate.command;

  @override
  String get description =>
      'The gate: judges the project, or the changed files of a session, '
      "with assay's rules, the SDK lints and the compiler.";

  @override
  Future<int> run() async {
    final arguments = argResults;
    if (arguments == null) throw StateError('The command has no arguments.');
    if (arguments.rest case [final first, ...]) {
      usageException('`$name` takes no argument, and was given `$first`.');
    }
    if (agentAdapters[arguments.option(agentOption)] case final adapter?) {
      return _runAsHook(adapter, arguments);
    }
    final targets = reportTargets;
    final atTurnEnd = arguments.option(_scopeOption) == ResultScope.changed.key;
    final session = _sessionOf(arguments, atTurnEnd: atTurnEnd);

    return _inProject((project, gate) async {
      final since = ChangeSinceOptions.of(
        arguments,
        project,
        git: environment.git,
        usage: usageException,
      );
      final GateRun run;
      try {
        run = atTurnEnd
            ? await gate.judgeChanges(project, session: session, since: since)
            : await gate.judgeProject(project);
      } on UnknownSession catch (exception) {
        usageException(
          '$exception Only a hook of an agent starts a session; a run by '
          'hand judges one that is known, and the most recently observed '
          'one when it is given none.',
        );
      } on NoChangeToJudge catch (exception) {
        usageException(_noChange(exception));
      }
      return _answer(run, targets, project);
    });
  }

  /// What a person is told who runs the judgement of the changed files
  /// where [exception] says that nothing says what the change is.
  String _noChange(NoChangeToJudge exception) =>
      '`$name --$_scopeOption ${ResultScope.changed.key}` has no change to '
      'judge: ${exception.why}. Name the session with `--$_sessionOption`, '
      'judge the change since a mark or a commit with '
      '`--${ChangeSinceOptions.since}` or `--${ChangeSinceOptions.base}`, or '
      'run `${runner?.executableName} $name` to judge the whole project.';

  /// The session that [arguments] name, or `null` when they name none. It
  /// is a usage error to name one for the project judgement, and to name
  /// one by nothing.
  String? _sessionOf(ArgResults arguments, {required bool atTurnEnd}) {
    final session = arguments.option(_sessionOption);
    if (session != null && !atTurnEnd) {
      usageException(
        '`--$_sessionOption` names the session whose changed files are '
        'judged, and belongs to `--$_scopeOption '
        '${ResultScope.changed.key}`.',
      );
    }
    if (session != null && session.isEmpty) {
      usageException('`--$_sessionOption` names no session.');
    }
    return session;
  }

  /// Runs [judge] with the project the command runs in and the gate that
  /// judges it. Whether the program and the project have the same version
  /// of assay is said first, on standard error.
  Future<int> _inProject(
    Future<int> Function(Project project, Gate gate) judge,
  ) async {
    final project = Project(environment.workingDirectory);
    try {
      versionAgreementWith(project);
      return await judge(
        project,
        Gate(
          rules: environment.rules,
          secondEngine: environment.secondEngine,
          now: environment.now,
          git: environment.git,
          fullReport: argResults?.option(_fullReportOption),
        ),
      );
    } finally {
      await project.dispose();
    }
  }

  /// Runs the command as the turn-end hook of the agent of [adapter]: the
  /// judgement at turn end of the session that the hook input on standard
  /// input names, answered as [adapter] says.
  ///
  /// Standard output holds the answer and nothing else. What the gate
  /// tells the person of the session is part of the answer, as [adapter]
  /// shows it, and changes nothing of what the agent is answered. What a
  /// person is told besides goes to standard error, and changes no answer:
  /// a warning, and that the baseline file or the full report could not be
  /// written.
  ///
  /// When the gate fails in the state the agent was last blocked in, the
  /// run says that the agent is released, and the answer is the one
  /// [adapter] has for that: the agent is not held again and is handed
  /// nothing more, and the person is shown that the gate still fails.
  ///
  /// When the gate could
  /// not run, whatever the cause, the answer is the one [adapter] has for
  /// that: nothing was judged, the agent is not held and is handed
  /// nothing, and the person is shown why, in a [couldNotRunNotice].
  Future<int> _runAsHook(AgentAdapter adapter, ArgResults arguments) async {
    _checkHookArguments(arguments);
    final program = runner?.executableName;
    final TurnEnd turnEnd;
    try {
      turnEnd = adapter.readTurnEnd(await environment.readInput());
    } on FormatException catch (exception) {
      return _write(
        adapter.couldNotRun(
          couldNotRunNotice(
            '${exception.message}.',
            next:
                'check how the turn-end hook is wired: `$program $name '
                '--$agentOption ${arguments.option(agentOption)}` reads the '
                'hook input of the turn end from standard input.',
          ),
        ),
      );
    }
    try {
      return await _inProject(
        (project, gate) => _answerAsHook(adapter, project, gate, turnEnd),
      );
    } on Object catch (error) {
      return _write(
        adapter.couldNotRun(
          couldNotRunNotice(
            '$error',
            next:
                'run `$program $name --$_scopeOption '
                '${ResultScope.changed.key} --$_sessionOption '
                '${turnEnd.session}` in the project to judge the change by '
                'hand.',
          ),
        ),
      );
    }
  }

  /// Fails with a usage error when [arguments], those of a run as the
  /// turn-end hook of an agent, name what such a run takes from the hook
  /// input or does not do: a session, another scope, a reporter.
  void _checkHookArguments(ArgResults arguments) {
    if (arguments.wasParsed(_sessionOption)) {
      usageException(
        '`--$agentOption` takes the session from the hook input, and was '
        'given `--$_sessionOption` as well.',
      );
    }
    final scope = arguments.option(_scopeOption);
    if (scope != ResultScope.changed.key && arguments.wasParsed(_scopeOption)) {
      usageException(
        '`--$agentOption` judges the changed files of a session, and was '
        'given `--$_scopeOption $scope`.',
      );
    }
    if (ChangeSinceOptions.givenIn(arguments) case [final given, ...]) {
      usageException(
        '`--$agentOption` takes the change from the session of the hook '
        'input, and was given `$given` as well.',
      );
    }
    const reporter = AssayCommand.reporterOption;
    if (arguments.wasParsed(reporter)) {
      usageException(
        '`--$agentOption` answers the agent in the protocol of its hooks, '
        'and was given `--$reporter` as well.',
      );
    }
  }

  /// Judges the change of the session that [turnEnd] names in [project]
  /// with [gate], and answers the agent as [adapter] says.
  ///
  /// The gate judges on every call, also when the agent is already
  /// continuing because of an earlier block, and wherever the agent
  /// works: what else the input says changes no judgement, and it is not
  /// what releases an agent either.
  ///
  /// What the session keeps of the answer, the state the agent was blocked
  /// in among it, is recorded after the answer is written.
  Future<int> _answerAsHook(
    AgentAdapter adapter,
    Project project,
    Gate gate,
    TurnEnd turnEnd,
  ) async {
    final run = await gate.judgeChanges(
      project,
      session: turnEnd.session,
      toAgent: true,
    );
    run.warnings.forEach(environment.err.writeln);
    [?run.baselineFailure, ?run.reportFailure].forEach(environment.err.writeln);
    final toPerson = run.toPerson.join('\n');
    final exitCode = _write(
      // Whether the agent is released from a gate that still fails is
      // the gate's to say; the adapter gives either answer its form.
      run.released
          ? adapter.released(toPerson)
          : adapter.answerTo(
              run.outcome.result,
              toPerson: toPerson.isEmpty ? null : toPerson,
            ),
    );
    await _recordAnswered(run);
    return exitCode;
  }

  /// Records that the agent was answered with [run], once the answer is
  /// out: standard output has taken all of it. A hook that is ended before
  /// that has recorded nothing, so the next turn end answers again.
  ///
  /// What goes wrong here goes to standard error and changes no answer:
  /// the answer is written, and a second one would leave the agent with
  /// none it can read. The next turn end then answers the same again.
  Future<void> _recordAnswered(GateRun run) async {
    try {
      // An answer that did not arrive was given to nobody.
      if (await environment.out.delivered()) run.recordAnswered();
    } on Object catch (error) {
      environment.err.writeln(
        'assay gate: what the session was answered could not be recorded, '
        'so the next turn end answers the same again: $error',
      );
    }
  }

  /// Writes [answer] and returns its exit code.
  int _write(HookAnswer answer) {
    environment.out.writeAsItIs(answer.out);
    environment.err.write(answer.err);
    return answer.exitCode;
  }

  /// Writes the result of [run] with each of [targets] and returns the exit
  /// code of the command: the answer of the gate to a person and to CI.
  /// Below a console report on standard output it says what a person is
  /// told of the run besides, and where the full report is.
  ///
  /// An agent is answered in the protocol of its hooks instead, by its
  /// agent adapter, which makes its answer of the same [GateRun].
  int _answer(GateRun run, List<ReportTarget> targets, Project project) {
    run.warnings.forEach(environment.err.writeln);
    final result = run.outcome.result;
    final exitCode = writeReports(result, targets, project);
    final toStandardOutput = targets.any(
      (target) => target.file == null && target.reporter == defaultReporter,
    );
    if (toStandardOutput) {
      environment.out.writeln();
      for (final note in [
        ...run.notes,
        'Full report: ${run.outcome.reportPath}',
      ]) {
        style
            .wrapped(note, first: '  ', paint: style.dim)
            .forEach(environment.out.writeln);
      }
    }
    final failures = [?run.baselineFailure, ?run.reportFailure];
    if (failures.isEmpty) return exitCode;
    failures.forEach(environment.err.writeln);
    // A report file that could not be written has shown the verdict.
    if (exitCode != ExitCodes.couldNotRun) {
      environment.err.writeln(const ConsoleReporter().verdict(result));
    }
    return ExitCodes.couldNotRun;
  }
}
