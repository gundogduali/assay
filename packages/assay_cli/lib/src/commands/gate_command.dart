import 'package:assay_cli/src/commands/assay_command.dart';
import 'package:assay_cli/src/commands/exit_codes.dart';
import 'package:assay_cli/src/gate/gate_run.dart';
import 'package:assay_cli/src/project/project.dart';
import 'package:assay_cli/src/reporters/console_reporter.dart';
import 'package:assay_cli/src/reporters/report_target.dart';
import 'package:assay_cli/src/result/result.dart';

/// `gate`: the gate, with both engines.
///
/// With `--scope project`, the default, it judges the whole project: the
/// judgement of CI. With `--scope changed` it judges the changed files of a
/// session of an AI coding agent: the judgement at turn end, which a person
/// runs by hand to see what the agent would be told. The session is the
/// one `--session` names, and else the most recently observed one.
///
/// It exits with 0 when the gate passes and with 1 when it fails; with 2 on
/// a configuration error, where its result still says that the gate failed,
/// and on a usage error, where it writes no result; and with 3 when assay
/// could not run, which includes a standard analysis command that could not
/// be started or did not end within its time limit, and a report that could
/// not be written.
final class GateCommand extends AssayCommand {
  /// Creates the command.
  GateCommand(super.environment) {
    argParser.addOption(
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
    );
    argParser.addOption(
      _sessionOption,
      help:
          'With `--scope ${ResultScope.changed.key}`: the session whose '
          'changed files are judged, by the identifier the agent gives it. '
          'The most recently observed session unless given.',
      valueHelp: 'identifier',
    );
    addReporterOption();
  }

  static const _scopeOption = 'scope';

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
    final targets = reportTargets;
    final atTurnEnd = arguments.option(_scopeOption) == ResultScope.changed.key;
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

    final project = Project(environment.workingDirectory);
    try {
      versionAgreementWith(project);
      final gate = Gate(
        rules: environment.rules,
        secondEngine: environment.secondEngine,
        now: environment.now,
        git: environment.git,
      );
      final GateRun run;
      try {
        run = atTurnEnd
            ? await gate.judgeChanges(project, session: session)
            : await gate.judgeProject(project);
      } on NoChangeToJudge catch (exception) {
        usageException(
          '`$name --$_scopeOption ${ResultScope.changed.key}` has no change '
          'to judge: ${exception.why}. Name the session with '
          '`--$_sessionOption`, or run `${runner?.executableName} $name` to '
          'judge the whole project.',
        );
      }
      return _answer(run, targets, project);
    } finally {
      await project.dispose();
    }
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
    final failure = run.reportFailure;
    if (failure == null) return exitCode;
    environment.err.writeln(failure);
    // A report file that could not be written has shown the verdict.
    if (exitCode != ExitCodes.couldNotRun) {
      environment.err.writeln(const ConsoleReporter().verdict(result));
    }
    return ExitCodes.couldNotRun;
  }
}
