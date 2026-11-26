import 'package:assay/assay.dart';
import 'package:assay_cli/src/cross_file/cross_file_checks.dart';
import 'package:assay_cli/src/engine/engine.dart';
import 'package:assay_cli/src/failure_text.dart';
import 'package:assay_cli/src/gate/gate_input.dart';
import 'package:assay_cli/src/mark/cross_file_mark.dart';
import 'package:assay_cli/src/printable.dart';
import 'package:assay_cli/src/project/project.dart';
import 'package:assay_cli/src/project_files/project_file_checks.dart';
import 'package:assay_cli/src/result/checks_run.dart';
import 'package:assay_cli/src/result/cross_file_report.dart';
import 'package:assay_cli/src/result/gate_run_facts.dart';
import 'package:assay_cli/src/result/result.dart';
import 'package:assay_cli/src/result/result_file.dart';
import 'package:assay_cli/src/result/result_violation.dart';
import 'package:meta/meta.dart';

/// The whole-project checks as the gate and the baseline commands run
/// them, once in a run, through assay's own engine: the cross-file checks
/// where [crossFile] says so, and the project-file checks where
/// [projectFiles] does.
///
/// Their results never fail anything, so nothing about them stops a run
/// either: a pass that throws is a run without results of its kind, which
/// says what it threw.
@immutable
final class WholeProjectPass {
  /// Creates the pass of the cross-file checks where [crossFile] says so
  /// and of the project-file checks where [projectFiles] does.
  const WholeProjectPass({this.crossFile = false, this.projectFiles = false});

  /// The pass that [command] asks for under [configuration]: of each kind
  /// of check it asks for of which one check at least is switched on, or
  /// `null` where there is none.
  static WholeProjectPass? askedBy(
    JudgingCommand command,
    Configuration configuration,
  ) {
    final pass = WholeProjectPass(
      crossFile: command.crossFile && runsUnder(configuration),
      projectFiles: command.projectFiles && projectFilesRunUnder(configuration),
    );
    return pass.crossFile || pass.projectFiles ? pass : null;
  }

  /// Whether the pass runs the cross-file checks.
  final bool crossFile;

  /// Whether the pass runs the project-file checks.
  final bool projectFiles;

  /// The names of the whole-project checks that exist, as the
  /// configuration and the entries of a baseline name them: the checks the
  /// commands `cross-file` and `project-files` run.
  static final Set<String> checkNames = {
    for (final analysis in crossFileAnalyses) analysis.check.key,
    for (final analysis in projectFileAnalyses) analysis.check.key,
  };

  /// Whether the cross-file checks run under [configuration]: at least one
  /// of them is switched on.
  static bool runsUnder(Configuration configuration) => crossFileAnalyses.any(
    (analysis) => configuration.crossFileCheck(analysis.check).enabled.value,
  );

  /// Whether the project-file checks run under [configuration]: at least
  /// one of them is switched on.
  static bool projectFilesRunUnder(Configuration configuration) =>
      projectFileAnalyses.any(
        (analysis) =>
            configuration.projectFileCheck(analysis.check).enabled.value,
      );

  /// The cross-file mark of [project] now: the results of the
  /// whole-project checks that stand, the cross-file and the project-file
  /// checks, under the configuration as it is now, with [rules]. They are
  /// found by a pass of their own through assay's own engine; the standard
  /// analysis command does not run.
  ///
  /// The mark is empty where no check runs: under a configuration that
  /// switches every one of them off or is in error. A kind whose pass
  /// throws adds nothing to it. Nothing then stood, as far as the gate
  /// knows, and what the checks find later is not in the mark.
  static Future<CrossFileMark> standingIn(
    Project project,
    RuleRegistry rules,
  ) async {
    final configuration = project.readConfiguration(rules);
    final pass = askedBy(
      const JudgingCommand('mark', crossFile: true, projectFiles: true),
      configuration,
    );
    if (pass == null) return CrossFileMark.empty;
    final standing = await pass.run(
      Engine(rules: rules),
      project,
      configuration,
    );
    return CrossFileMark.ofResults([
      for (final violation in standing.violations) violation.fingerprint,
    ]);
  }

  /// Runs the checks of this pass on [project] under [configuration]
  /// through [engine], the project-file checks first, and gives what each
  /// kind found and how long that took. On a change, which [touched] says
  /// the files of, the project-file checks that judge each of their files
  /// apart read only those it touched (see [ProjectFileChecks.run]).
  Future<WholeProjectRun> run(
    Engine engine,
    Project project,
    Configuration configuration, {
    bool Function(String path)? touched,
  }) async => WholeProjectRun._(
    projectFiles: projectFiles
        ? await _timed(
            () => ProjectFileChecks(
              engine,
            ).run(project, configuration, touched: touched),
          )
        : null,
    crossFile: crossFile
        ? await _timed(
            () => CrossFileChecks(engine).run(project, configuration),
          )
        : null,
  );

  /// What [checks] give, a run of one kind of check, and how long it took;
  /// or what it threw, in one line as a terminal shows it.
  static Future<WholeProjectPart> _timed(
    Future<AssayResult> Function() checks,
  ) async {
    final watch = Stopwatch()..start();
    try {
      final result = await checks();
      return WholeProjectPart._(result: result, took: watch.elapsed);
    } on Object catch (error) {
      final thrown = firstLineOf('$error');
      return WholeProjectPart._(
        took: watch.elapsed,
        failure: printable(thrown.isEmpty ? '${error.runtimeType}' : thrown),
      );
    }
  }
}

/// What the run of one kind of whole-project check gave: the cross-file
/// checks, or the project-file checks.
@immutable
final class WholeProjectPart {
  const WholeProjectPart._({required this.took, this.result, this.failure});

  /// What the checks found, or `null` when their run threw.
  final AssayResult? result;

  /// How long their run took.
  final Duration took;

  /// What their run threw, in one line as a terminal shows it, or `null`
  /// when it did not.
  final String? failure;

  /// What the run says of itself: which checks ran, and why they did not
  /// judge some part of the project.
  ChecksRun? get _report => result?.checksRun;
}

/// A kind of whole-project check, as the notes of a run name it.
enum _Kind {
  crossFile('Cross-file checks', 'pass', 'cross-file'),
  projectFile('Project-file checks', 'run', 'project-file');

  const _Kind(this.title, this.run, this.adjective);

  /// The name of the kind that a note begins with.
  final String title;

  /// What a note calls the run of the checks of the kind.
  final String run;

  /// The kind as a word before "check".
  final String adjective;
}

/// What one run of the whole-project checks gave, in a run of the gate or
/// of a baseline command: the cross-file checks where they ran, and the
/// project-file checks where they ran.
final class WholeProjectRun {
  WholeProjectRun._({this.crossFile, this.projectFiles});

  /// What became of the pass of the cross-file checks of [run], or of a
  /// run of no whole-project check, `null`: it did not run where the run
  /// did not ask for it, whatever became of the project-file checks.
  static CrossFilePassStatus statusOf(WholeProjectRun? run) =>
      switch (run?.crossFile) {
        null => CrossFilePassStatus.notRun,
        WholeProjectPart(failure: _?) => CrossFilePassStatus.failed,
        _ => CrossFilePassStatus.ran,
      };

  /// What the cross-file checks gave, or `null` where they did not run.
  final WholeProjectPart? crossFile;

  /// What the project-file checks gave, or `null` where they did not run.
  final WholeProjectPart? projectFiles;

  /// The parts of the run, each with its kind.
  List<(_Kind, WholeProjectPart)> get _parts => [
    if (crossFile case final part?) (_Kind.crossFile, part),
    if (projectFiles case final part?) (_Kind.projectFile, part),
  ];

  /// The results of both kinds: those of the cross-file checks, then those
  /// of the project-file checks.
  List<ResultViolation> get violations => [
    for (final (_, part) in _parts) ...?part.result?.violations,
  ];

  /// The checks that ran, each on the whole project: none of the
  /// project-file checks that could not tell which files they judge.
  Set<String> get checksThatRan => {
    for (final (_, part) in _parts)
      ...?part._report?.namesWith(CrossFileCheckStatus.ran),
  }.difference({...?projectFiles?.result?.projectFiles?.judgedNoFile});

  /// The files in which the checks could not judge: for the cross-file
  /// checks those that do not compile, in an excluded path as well, the
  /// translation files that `unused_l10n` could not judge, and the Dart
  /// files of a package whose type is not known; for the project-file
  /// checks the files they read and could not judge, and those a check set
  /// aside on a change, which did not touch them.
  Set<String> get notChecked => {
    for (final file in crossFile?.result?.files ?? const <ResultFile>[])
      if (file.status == FileStatus.notJudged) file.path,
    ...?crossFile?.result?.crossFile?.notChecked,
    ...?projectFiles?.result?.projectFiles?.notChecked,
    ...?projectFiles?.result?.projectFiles?.setAside,
  };

  /// What the checks found, for a decision of the gate on a change: every
  /// result, those the baseline knows among them, and the compile errors of
  /// the files that are not among [changedFiles], which the gate reports
  /// and does not fail on. A changed file that does not compile is one the
  /// two engines report themselves.
  WholeProjectResults resultsBeside(Set<String> changedFiles) =>
      WholeProjectResults(
        violations: violations,
        compileErrors: [
          for (final error
              in crossFile?.result?.compileErrors ?? const <CompileError>[])
            if (!changedFiles.contains(error.file)) error,
        ],
      );

  /// What the checks found, for the project judgement: every result. The
  /// two engines judged every file there, and report each file that does
  /// not compile themselves.
  WholeProjectResults get resultsOfTheProject =>
      WholeProjectResults(violations: violations);

  /// What a person is told of the run besides its results, each note
  /// beginning with the kind of check it is of: a pass that failed, and
  /// that it is a defect of assay, a check that failed, and why the checks
  /// did not judge some part of the project. Nothing for a run in which
  /// every check that is on ran and judged everywhere.
  List<String> get notes => [
    for (final (kind, part) in _parts)
      if (part.failure case final thrown?)
        '${kind.title}: the ${kind.run} failed with `$thrown`, so no result '
            'of a ${kind.adjective} check is reported. That is a defect of '
            'assay, not of the project.',
    for (final (kind, part) in _parts) ..._failedChecksOf(kind, part),
    for (final (kind, part) in _parts)
      for (final why in part._report?.whyNotChecked ?? const <String>[])
        '${kind.title}: $why',
  ];

  /// What a person is told of each check of [part], of [kind], that threw
  /// while it ran.
  static Iterable<String> _failedChecksOf(
    _Kind kind,
    WholeProjectPart part,
  ) => [
    for (final check in part._report?.checks ?? const <CrossFileCheckOutcome>[])
      if (check.status == CrossFileCheckStatus.failed)
        '${kind.title}: `${check.name}`: ${check.failure ?? 'it failed.'}',
  ];
}
