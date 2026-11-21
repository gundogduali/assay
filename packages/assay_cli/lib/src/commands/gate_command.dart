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
/// judgement of CI.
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
      allowed: [ResultScope.project.key],
      allowedHelp: {
        ResultScope.project.key: 'The whole project: the judgement of CI.',
      },
      defaultsTo: ResultScope.project.key,
    );
    addReporterOption();
  }

  static const _scopeOption = 'scope';

  @override
  String get name => Gate.command;

  @override
  String get description =>
      "Judges the project with assay's rules, the SDK lints and the "
      'compiler: the gate.';

  @override
  Future<int> run() async {
    final arguments = argResults;
    if (arguments == null) throw StateError('The command has no arguments.');
    if (arguments.rest case [final first, ...]) {
      usageException('`$name` takes no argument, and was given `$first`.');
    }
    final targets = reportTargets;

    final project = Project(environment.workingDirectory);
    try {
      versionAgreementWith(project);
      final gate = Gate(
        rules: environment.rules,
        secondEngine: environment.secondEngine,
      );
      return _answer(await gate.judgeProject(project), targets, project);
    } finally {
      await project.dispose();
    }
  }

  /// Writes the result of [run] with each of [targets] and returns the exit
  /// code of the command.
  int _answer(GateRun run, List<ReportTarget> targets, Project project) {
    final result = run.outcome.result;
    final exitCode = writeReports(result, targets, project);
    final toStandardOutput = targets.any(
      (target) => target.file == null && target.reporter == defaultReporter,
    );
    if (toStandardOutput) {
      environment.out
        ..writeln()
        ..writeln(
          style
              .wrapped(
                'Full report: ${run.outcome.reportPath}',
                first: '  ',
                paint: style.dim,
              )
              .join('\n'),
        );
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
