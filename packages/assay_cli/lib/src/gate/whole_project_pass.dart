import 'package:assay/assay.dart';
import 'package:assay_cli/src/cross_file/cross_file_checks.dart';
import 'package:assay_cli/src/engine/engine.dart';
import 'package:assay_cli/src/failure_text.dart';
import 'package:assay_cli/src/gate/gate_input.dart';
import 'package:assay_cli/src/mark/cross_file_mark.dart';
import 'package:assay_cli/src/printable.dart';
import 'package:assay_cli/src/project/project.dart';
import 'package:assay_cli/src/result/cross_file_report.dart';
import 'package:assay_cli/src/result/gate_run_facts.dart';
import 'package:assay_cli/src/result/result.dart';
import 'package:assay_cli/src/result/result_file.dart';
import 'package:assay_cli/src/result/result_violation.dart';

/// The cross-file checks as the gate and the baseline commands run them:
/// on the whole project, once in a run, through assay's own engine.
///
/// Their results never fail anything, so nothing about them stops a run
/// either: a pass that throws is a run without cross-file results, which
/// says what it threw.
final class WholeProjectPass {
  /// Creates the pass that runs the cross-file checks that exist.
  const WholeProjectPass();

  /// The names of the cross-file checks that exist, as the configuration
  /// and the entries of a baseline name them: the checks the command
  /// `cross-file` runs.
  static final Set<String> checkNames = {
    for (final analysis in crossFileAnalyses) analysis.check.key,
  };

  /// Whether the cross-file checks run under [configuration]: at least one
  /// of them is switched on.
  static bool runsUnder(Configuration configuration) => crossFileAnalyses.any(
    (analysis) => configuration.crossFileCheck(analysis.check).enabled.value,
  );

  /// The cross-file mark of a session that is first observed now in
  /// [project]: the results of the cross-file checks that stand, under the
  /// configuration as it is now, with [rules]. They are found by a pass of
  /// their own through assay's own engine; the standard analysis command
  /// does not run.
  ///
  /// The mark is empty where no check runs: under a configuration that
  /// switches every one of them off or is in error, and where the pass
  /// throws. Nothing then stood, as far as the gate knows, and what the
  /// checks find later is handed over.
  static Future<CrossFileMark> standingIn(
    Project project,
    RuleRegistry rules,
  ) async {
    final configuration = project.readConfiguration(rules);
    if (!runsUnder(configuration)) return CrossFileMark.empty;
    final standing = await run(Engine(rules: rules), project, configuration);
    return CrossFileMark.ofResults([
      for (final violation
          in standing.result?.violations ?? const <ResultViolation>[])
        violation.fingerprint,
    ]);
  }

  /// Runs the cross-file checks on [project] under [configuration] through
  /// [engine], and gives what they found and how long that took.
  static Future<WholeProjectRun> run(
    Engine engine,
    Project project,
    Configuration configuration,
  ) async {
    final watch = Stopwatch()..start();
    try {
      final result = await CrossFileChecks(engine).run(project, configuration);
      return WholeProjectRun._(result: result, took: watch.elapsed);
    } on Object catch (error) {
      final thrown = firstLineOf('$error');
      return WholeProjectRun._(
        took: watch.elapsed,
        failure: printable(thrown.isEmpty ? '${error.runtimeType}' : thrown),
      );
    }
  }
}

/// What one run of the cross-file checks on the whole project gave, in a
/// run of the gate or of a baseline command.
final class WholeProjectRun {
  WholeProjectRun._({required this.took, this.result, this.failure});

  /// What became of the pass of [run], a run of the cross-file checks, or
  /// `null` where they did not run.
  static CrossFilePassStatus statusOf(WholeProjectRun? run) => switch (run) {
    null => CrossFilePassStatus.notRun,
    WholeProjectRun(failure: _?) => CrossFilePassStatus.failed,
    _ => CrossFilePassStatus.ran,
  };

  /// What the checks found, or `null` when the pass threw.
  final AssayResult? result;

  /// How long the pass and the checks took together.
  final Duration took;

  /// What the pass threw, in one line as a terminal shows it, or `null`
  /// when it did not.
  final String? failure;

  /// The checks that ran, each on the whole project.
  Set<String> get checksThatRan => {
    ...?result?.crossFile?.namesWith(CrossFileCheckStatus.ran),
  };

  /// The checks that threw while they ran, each with what it threw.
  List<CrossFileCheckOutcome> get failedChecks => [
    for (final check
        in result?.crossFile?.checks ?? const <CrossFileCheckOutcome>[])
      if (check.status == CrossFileCheckStatus.failed) check,
  ];

  /// The files in which the checks could not judge: those that do not
  /// compile, in an excluded path as well, the translation files that
  /// `unused_l10n` could not judge, and the Dart files of a package whose
  /// type is not known.
  Set<String> get notChecked => {
    for (final file in result?.files ?? const <ResultFile>[])
      if (file.status == FileStatus.notJudged) file.path,
    ...?result?.crossFile?.notChecked,
  };

  /// What the checks found, for a decision of the gate at turn end: every
  /// result, those the baseline knows among them, and the compile errors of
  /// the files that are not among [changedFiles], which the gate reports
  /// and does not fail on. A changed file that does not compile is one the
  /// two engines report themselves.
  WholeProjectResults resultsBeside(Set<String> changedFiles) =>
      WholeProjectResults(
        violations: result?.violations ?? const [],
        compileErrors: [
          for (final error in result?.compileErrors ?? const <CompileError>[])
            if (!changedFiles.contains(error.file)) error,
        ],
      );

  /// What the checks found, for the project judgement: every result. The
  /// two engines judged every file there, and report each file that does
  /// not compile themselves.
  WholeProjectResults get resultsOfTheProject =>
      WholeProjectResults(violations: result?.violations ?? const []);

  /// What a person is told of the run besides its results: a check that
  /// failed, or the pass that failed, and that it is a defect of assay,
  /// and why the checks did not judge some part of the project. Nothing
  /// for a run in which every check that is on ran and judged everywhere.
  List<String> get notes => [
    if (failure case final thrown?)
      'Cross-file checks: the pass failed with `$thrown`, so no result of '
          'a cross-file check is reported. That is a defect of assay, not '
          'of the project.',
    for (final check in failedChecks)
      'Cross-file checks: `${check.name}`: ${check.failure}',
    for (final why in result?.crossFile?.whyNotChecked ?? const <String>[])
      'Cross-file checks: $why',
  ];
}
