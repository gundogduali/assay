import 'package:args/args.dart';
import 'package:assay_cli/src/baseline/baseline.dart';
import 'package:assay_cli/src/baseline/baseline_file.dart';
import 'package:assay_cli/src/baseline/baseline_matching.dart';
import 'package:assay_cli/src/baseline/baseline_run.dart';
import 'package:assay_cli/src/commands/assay_command.dart';
import 'package:assay_cli/src/commands/exit_codes.dart';
import 'package:assay_cli/src/engine/engine.dart';
import 'package:assay_cli/src/project/project.dart';
import 'package:assay_cli/src/reporters/console_reporter.dart';
import 'package:assay_cli/src/result/result.dart';
import 'package:assay_cli/src/result/result_baseline.dart';
import 'package:assay_cli/src/result/result_configuration.dart';

/// `check [paths…]`: judges the project, or the given paths, with assay's
/// engine only: assay's rules, no SDK lints.
///
/// It honours the baseline once the project has a baseline file: a
/// violation the baseline holds is `known` and does not fail it, and an
/// entry that no longer matches is removed from the file as it runs, within
/// the files it judged. With `--no-baseline` it judges as if there were no
/// baseline, and reads and removes nothing.
final class CheckCommand extends AssayCommand {
  /// Creates the command.
  CheckCommand(super.environment) {
    addReporterOption();
    argParser.addFlag(
      _noBaselineFlag,
      negatable: false,
      help:
          'Judge as if there were no baseline: every violation is shown '
          'and counts, and nothing is removed from the baseline.',
    );
  }

  static const _noBaselineFlag = 'no-baseline';

  @override
  String get name => 'check';

  @override
  String get description =>
      "Judges the project, or the given paths, with assay's rules.";

  @override
  String get invocation => '${runner?.executableName} $name [paths…]';

  @override
  Future<int> run() async {
    final arguments = argResults;
    if (arguments == null) throw StateError('The command has no arguments.');
    final targets = reportTargets;

    final project = Project(environment.workingDirectory);
    try {
      versionAgreementWith(project);
      final (:result, :failure) = await _judged(project, arguments);
      final exitCode = writeReports(result, targets, project);
      if (failure == null) return exitCode;
      environment.err.writeln(failure);
      // A report file that could not be written has shown the verdict.
      if (exitCode != ExitCodes.couldNotRun) {
        environment.err.writeln(const ConsoleReporter().verdict(result));
      }
      return ExitCodes.couldNotRun;
    } finally {
      await project.dispose();
    }
  }

  /// Judges [project], or the paths that [arguments] name in it, against
  /// its baseline unless [arguments] say to leave the baseline out. With
  /// the result comes what to tell the person when the baseline file could
  /// not be written, or `null`.
  Future<({AssayResult result, String? failure})> _judged(
    Project project,
    ArgResults arguments,
  ) async {
    final paths = [for (final path in arguments.rest) _pathOf(path, project)];
    final file = BaselineFile(project.root);
    final (:baseline, :errors) = arguments.flag(_noBaselineFlag)
        ? (baseline: null, errors: const <ResultConfigurationError>[])
        : readBaseline(file);
    // A configuration in error is judged like any other: the engine then
    // judges nothing, and the result names the configuration errors. A
    // baseline file that cannot be read is one of them.
    final judged = await Engine(rules: environment.rules).judge(
      project,
      project.readConfiguration(environment.rules),
      paths: paths,
      command: JudgingCommand(name, otherConfigurationErrors: errors),
    );
    if (baseline == null || judged.configuration.errors.isNotEmpty) {
      return (result: judged, failure: null);
    }
    final match = matchBaseline(
      baseline,
      baselineRunOf(
        judged,
        baseline: baseline,
        project: project,
        judgesRule: ownEngineJudges,
        paths: paths,
      ),
    );
    final (:state, :failure) = _shrunk(file, baseline, match);
    return (result: judged.withBaseline(state), failure: failure);
  }

  /// Removes from [file] the entries of [baseline] that no longer match, as
  /// [match] names them, and gives the state of the baseline after that.
  ///
  /// The baseline shrinks by itself: what no longer matches goes as the
  /// command runs. When the file cannot be written, nothing was removed,
  /// and what to tell the person comes with the state.
  ({ResultBaseline state, String? failure}) _shrunk(
    BaselineFile file,
    Baseline baseline,
    BaselineMatch match,
  ) {
    final shrunk = baseline.without(match.noLongerMatching);
    final failure = shrunk.size == baseline.size
        ? null
        : writeBaseline(file, shrunk);
    final left = failure == null ? shrunk : baseline;
    return (
      state: ResultBaseline(
        file: Baseline.fileName,
        size: left.size,
        removedNow: baseline.size - left.size,
        growth: left.growth,
        known: match.known,
      ),
      failure: failure,
    );
  }

  /// The absolute path of [path], a path the command was given.
  String _pathOf(String path, Project project) {
    final absolute = project.absolutePath(path);
    if (!project.contains(absolute)) {
      usageException('The path `$path` is outside the project.');
    }
    if (!project.exists(absolute)) {
      usageException('There is no file or directory at `$path`.');
    }
    return absolute;
  }
}
