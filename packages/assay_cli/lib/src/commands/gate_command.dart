import 'package:args/args.dart';
import 'package:assay_cli/src/commands/assay_command.dart';
import 'package:assay_cli/src/commands/change_since_options.dart';
import 'package:assay_cli/src/commands/compare_with_option.dart';
import 'package:assay_cli/src/commands/snapshot_option.dart';
import 'package:assay_cli/src/coverage/lcov_report.dart';
import 'package:assay_cli/src/gate/change_since.dart';
import 'package:assay_cli/src/gate/gate.dart';
import 'package:assay_cli/src/gate/gate_run.dart';
import 'package:assay_cli/src/project/project.dart';
import 'package:assay_cli/src/reporters/console_spans.dart';
import 'package:assay_cli/src/reporters/report_target.dart';
import 'package:assay_cli/src/result/verdict.dart';

/// `gate`: the gate, with both engines.
///
/// With `--scope project`, the default, it judges the whole project
/// against the baseline: the judgement of CI, which says the size of the
/// baseline and how it grew. With `--scope changed` it judges the changed
/// files of a change, to which the baseline does not apply, and fails on
/// what the change added to the baseline. Either removes from the baseline
/// file the entries that no longer match.
///
/// The change is what differs from the commit that is checked out, unless
/// `--since <mark file>` or `--base <commit>` says what it is the change
/// since: a mark that `assay mark` wrote, or a commit. The two do not go
/// together. In a project that is in no repository, git cannot say what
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
/// With `--coverage <lcov file>` it judges the gate conditions under
/// `assay.gate` by the line coverage of that coverage report, which the
/// project's own tests wrote: assay reads it and runs no test, and reads
/// none it is not given, so that without the option a condition is never
/// judged and fails nothing. A report that cannot be read, is not lcov or
/// names no file of the project is a usage error.
///
/// With `--duplication` it judges the gate conditions under
/// `assay.gate.duplication` by the duplicated code that the cross-file
/// check `duplicated_code` finds, and runs the cross-file pass for them on
/// a change whatever the change holds. Without the flag, as at the turn
/// end of an agent, a condition on duplication is never judged and fails
/// nothing.
///
/// With `--snapshot <file or directory>` the judgement of the whole
/// project is recorded as a snapshot there once the reports are written:
/// the verdict, the violations by tier and by rule, the suppressions, the
/// baseline, and the line coverage and the duplicated code where they were
/// judged. A snapshot that cannot be written ends the command with 3.
///
/// With `--compare-with <file or directory>` the Markdown summary says how
/// the project moved since a point of the snapshots there, as a trend
/// makes its points: on a change since a commit that of the commit where
/// they hold one, else their latest point; on a change the measures of the
/// whole project alone. They are read before the run, and what they hold
/// never changes the verdict or the exit code: the snapshots of another
/// package, of a newer version and what cannot be read are passed by, and
/// where no snapshot of the project's package is there, a note on standard
/// error and in the summary says so, with what was passed by, and the gate
/// runs on. No other report shows the comparison.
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
            'The changed files: what differs from the commit that is '
            'checked out, or since `--${ChangeSinceOptions.since}` or '
            '`--${ChangeSinceOptions.base}`.',
      },
      defaultsTo: ResultScope.project.key,
    );
    ChangeSinceOptions.addTo(argParser);
    addReporterOption();
    _addFullReportOption(argParser);
    argParser
      ..addOption(
        _coverageOption,
        valueHelp: 'lcov file',
        help:
            'A coverage report in the lcov format that the tests of the '
            'project wrote, by a path absolute or relative to the project '
            'root: the gate conditions under assay.gate.coverage are judged '
            'by it. assay runs no test.',
      )
      ..addFlag(
        _duplicationFlag,
        negatable: false,
        help:
            'Judge the gate conditions under assay.gate.duplication by the '
            'duplicated code that the cross-file check duplicated_code finds.',
      );
    SnapshotOption.addTo(argParser);
    CompareWithOption.addTo(argParser);
  }

  static const _coverageOption = 'coverage';

  static const _duplicationFlag = 'duplication';

  static const _scopeOption = 'scope';

  static const _fullReportOption = 'full-report';

  static void _addFullReportOption(ArgParser parser) => parser.addOption(
    _fullReportOption,
    valueHelp: 'path',
    help:
        'Where the full report is written, by a path absolute or relative to '
        'the project root. Under `.dart_tool/assay/reports/` unless given.',
  );

  @override
  String get name => Gate.command;

  @override
  String get description =>
      'The gate: judges the project, or its changed files, with '
      "assay's rules, the SDK lints and the compiler.";

  @override
  Future<int> run() {
    final arguments = argResults;
    if (arguments == null) throw StateError('The command has no arguments.');
    if (arguments.rest case [final first, ...]) {
      usageException('`$name` takes no argument, and was given `$first`.');
    }
    final targets = reportTargets;
    final changed = arguments.option(_scopeOption) == ResultScope.changed.key;
    if (changed && SnapshotOption.of(arguments) != null) {
      usageException(
        '`$name --$_scopeOption ${ResultScope.changed.key}` takes no '
        '`--${SnapshotOption.name}`: a snapshot records the whole project. '
        'Run `$programName $name --${SnapshotOption.name} <file or '
        'directory>` to judge the whole project and record it.',
      );
    }

    return _inProject((project, gate) async {
      final since = ChangeSinceOptions.of(
        arguments,
        project,
        git: environment.git,
        usage: usageException,
      );
      final compareWith = CompareWithOption.of(arguments);
      final compared = compareWith?.read(
        project,
        base: switch (since) {
          SinceCommit(:final commit) => commit,
          _ => null,
        },
        note: environment.err.writeln,
        usage: usageException,
      );
      final run = await _judged(gate, project, since: since, changed: changed);
      return _answer(run, targets, project, compared: compared);
    });
  }

  /// The run of [gate] in [project]: the judgement of the change since
  /// what [since] names where [changed] says so, else of the whole project.
  /// Where nothing says what the change is, or the coverage report cannot
  /// be read, it is a usage error.
  Future<GateRun> _judged(
    Gate gate,
    Project project, {
    required ChangeSince? since,
    required bool changed,
  }) async {
    try {
      return changed
          ? await gate.judgeChanges(project, since: since)
          : await gate.judgeProject(project);
    } on NoChangeToJudge catch (exception) {
      usageException(_noChange(exception));
    } on CoverageReportException catch (exception) {
      usageException(exception.message);
    }
  }

  /// What a person is told who runs the judgement of the changed files
  /// where [exception] says that nothing says what the change is.
  String _noChange(NoChangeToJudge exception) =>
      '`$name --$_scopeOption ${ResultScope.changed.key}` has no change to '
      'judge: ${exception.why}. Judge the change since a mark or a commit with '
      '`--${ChangeSinceOptions.since}` or `--${ChangeSinceOptions.base}`, or '
      'run `$programName $name` to judge the whole project.';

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
          git: environment.git,
          fullReport: argResults?.option(_fullReportOption),
          coverageReport: argResults?.option(_coverageOption),
          judgeDuplication: argResults?.flag(_duplicationFlag) ?? false,
        ),
      );
    } finally {
      await project.dispose();
    }
  }

  /// Writes the result of [run], with what it says of the snapshots it
  /// was [compared] with where it was, with each of [targets], and its
  /// snapshot where one is asked for, and returns the exit code of the
  /// command: the answer of the gate to a person and to CI. Below a console
  /// report on standard output it says what a person is told of the run
  /// besides, and where the full report is.
  int _answer(
    GateRun run,
    List<ReportTarget> targets,
    Project project, {
    ComparedSnapshots? compared,
  }) {
    run.warnings.forEach(environment.err.writeln);
    final result = switch (compared) {
      final compared? => compared.comparedIn(
        run.outcome.result,
        project: project,
        now: environment.now(),
      ),
      null => run.outcome.result,
    };
    final exitCode = writeReports(result, targets, project);
    final snapshotFailure = SnapshotOption.of(
      argResults,
    )?.write(result, project, environment);
    final toStandardOutput = targets.any(
      (target) => target.file == null && target.reporter == defaultReporter,
    );
    if (toStandardOutput) {
      environment.out.writeln();
      final page = this.page;
      for (final note in [
        ...run.notes,
        'Full report: ${run.outcome.reportPath}',
      ]) {
        page
            .lines([Span(note, paint: style.dim)])
            .forEach(environment.out.writeln);
      }
    }
    return endedWith(
      [?run.baselineFailure, ?run.reportFailure, ?snapshotFailure],
      result,
      exitCode,
    );
  }
}
