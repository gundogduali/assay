import 'package:assay/assay.dart';
import 'package:assay_cli/src/engine/engine.dart';
import 'package:assay_cli/src/project/project.dart';
import 'package:assay_cli/src/result/result.dart';
import 'package:assay_cli/src/result/result_configuration.dart';
import 'package:assay_cli/src/result/result_file.dart';
import 'package:assay_cli/src/result/result_violation.dart';
import 'package:assay_cli/src/result/verdict.dart';
import 'package:assay_cli/src/second_engine/second_engine.dart';
import 'package:assay_cli/src/second_engine/second_engine_outcome.dart';
import 'package:meta/meta.dart';

/// The files of a project that both engines are run on, where they are not
/// run on the whole of it.
@immutable
final class FilesToJudge {
  /// Creates the files to judge: [files], each a path relative to the
  /// project root with forward slashes, and beside them the files that no
  /// engine can be run on, of each of which [notJudged] says why it is not
  /// judged.
  const FilesToJudge(this.files, {this.notJudged = const []});

  /// The files the engines are run on.
  final List<String> files;

  /// Why each file that no engine could be run on is not judged.
  final List<CompileError> notJudged;
}

/// The two engines of the gate, run side by side on a project:
/// assay's own engine for assay's rules, and the standard analysis command
/// for the SDK lints and the compile errors.
///
/// The gate judges with them, and so do the commands that maintain the
/// baseline, which holds the violations of both.
///
/// A run that fails while the standard analysis command runs stops that
/// command, with every process it started, before it ends.
final class BothEngines {
  /// Creates the pair that judges with [rules] and with the second engine
  /// that [secondEngine] makes for them.
  BothEngines({
    required this.rules,
    required SecondEngine Function(RuleRegistry rules) secondEngine,
  }) : _secondEngine = secondEngine;

  /// The rules of assay that assay's own engine judges with.
  final RuleRegistry rules;

  final SecondEngine Function(RuleRegistry rules) _secondEngine;

  /// Runs both engines on [project] under [configuration], for [command]:
  /// on the whole project, or on the files of [only].
  ///
  /// No engine is run under a configuration in error, where nothing can be
  /// judged reliably, and none where [only] holds no file: both engines
  /// take no file to mean the whole project.
  ///
  /// Throws the [SecondEngineFailure] of a standard analysis command that
  /// could not be run or did not end within its time limit: nothing is
  /// known then of the files the command was run on.
  Future<BothEnginesRun> judge(
    Project project,
    Configuration configuration, {
    required JudgingCommand command,
    FilesToJudge? only,
  }) async {
    final engine = Engine(rules: rules);
    final files = only?.files;
    final resultConfiguration = engine.configurationOf(
      project,
      configuration,
      otherConfigurationErrors: command.otherConfigurationErrors,
    );
    if (resultConfiguration.errors.isNotEmpty ||
        (files != null && files.isEmpty)) {
      return BothEnginesRun._notRun(command, resultConfiguration, only);
    }

    // Side by side: the standard analysis command runs in a process of its
    // own while assay's engine judges in this one, so the wait is the
    // longer of the two.
    final started = _secondEngine(rules).start(project, files: files);
    // A process of the operating system is started from the event loop and
    // not by the call that asks for it, and assay's engine keeps the loop
    // to itself for as long as it judges. The loop turns once here, so
    // that the command is running before the engine begins: without this
    // the command would start when the engine has ended, and the wait
    // would be the sum of the two.
    await Future<void>.delayed(Duration.zero);
    final (:own, :took) = await _judgedOrStopped(
      started,
      () => engine.judge(
        project,
        configuration,
        paths: [
          for (final file in files ?? const <String>[])
            project.absolutePath(file),
        ],
        command: command,
      ),
    );
    return BothEnginesRun._ofBoth(
      own,
      await started.outcome,
      ownEngine: took,
      notJudged: only?.notJudged ?? const [],
    );
  }

  /// What [judging], the judgement of assay's own engine, gives, and how
  /// long it took, while the standard analysis command [started] runs.
  ///
  /// When the judgement fails, nobody will read what the command reports.
  /// It is not left to run on to its time limit: it is ended, with every
  /// process it started, and what the engine threw is what the run ends
  /// with.
  static Future<({AssayResult own, Duration took})> _judgedOrStopped(
    SecondEngineRun started,
    Future<AssayResult> Function() judging,
  ) async {
    final watch = Stopwatch()..start();
    try {
      final own = await judging();
      return (own: own, took: watch.elapsed);
    } on Object {
      await started.stop();
      rethrow;
    }
  }
}

/// What the two engines found in one run.
final class BothEnginesRun {
  BothEnginesRun._({
    required this.own,
    this.second,
    this.ownEngine = Duration.zero,
    this.notJudged = const [],
  });

  /// What a run found in which no engine was run, for [command] under
  /// [configuration]: the result of a judgement of no file, and why each
  /// file of [only] that no engine could be run on is not judged.
  BothEnginesRun._notRun(
    JudgingCommand command,
    ResultConfiguration configuration,
    FilesToJudge? only,
  ) : this._(
        notJudged: only?.notJudged ?? const [],
        own: AssayResult.ofNoFile(
          command: command.name,
          scope: ResultScope.project,
          configuration: configuration,
        ),
      );

  /// What the two engines found: [own] is what assay's own engine found in
  /// the time [ownEngine], and [second] what the standard analysis command
  /// gave.
  ///
  /// Throws [second] when it is the failure of the command: nothing is
  /// known then of the files the command was run on.
  factory BothEnginesRun._ofBoth(
    AssayResult own,
    SecondEngineOutcome second, {
    required Duration ownEngine,
    required List<CompileError> notJudged,
  }) => switch (second) {
    SecondEngineFailure() => throw second,
    SecondEngineResult() => BothEnginesRun._(
      own: own,
      second: second,
      ownEngine: ownEngine,
      notJudged: notJudged,
    ),
  };

  /// What assay's own engine found, or the result of a judgement of no
  /// file.
  final AssayResult own;

  /// What the standard analysis command reported, or `null` when it was not
  /// run.
  final SecondEngineResult? second;

  /// How long assay's own engine took.
  final Duration ownEngine;

  /// Why each changed file that no engine could be run on is not judged.
  final List<CompileError> notJudged;

  /// Whether the engines were run. They were not under a configuration in
  /// error, nor on no file.
  bool get ran => second != null;

  /// Whether an engine of the run is responsible for a rule, switched on
  /// or not: what a run tells the baseline of each rule by its name. Where
  /// the engines [ran] one of them is, whatever the name: assay's own
  /// engine for the rules of assay, and the standard analysis command for
  /// every other name, which is an SDK lint or a warning of the analyzer's
  /// own.
  bool judgesRule(String _) => ran;

  /// The merged analysis result. The violations of assay's rules are those
  /// of assay's own engine, and what the second engine returns is added:
  /// it has dropped assay's rule names and what the command wrote twice.
  /// The violations are in the order of their files and in source order in
  /// each. A compile error that both engines report is in it twice; the
  /// decision of the gate counts it once. A file of [notJudged] is in it by
  /// the reason it is not judged, among the compile errors.
  ///
  /// A file that either engine reports a compile error in is not judged,
  /// whatever the other engine made of it, and no violation in it is
  /// reported.
  AssayResult merged() {
    final compileErrors = [
      ...own.compileErrors,
      ...?second?.compileErrors,
      ...notJudged,
    ];
    final notCompiling = {for (final error in compileErrors) error.file};
    return AssayResult(
      command: own.command,
      scope: own.scope,
      configuration: own.configuration,
      files: [
        for (final file in own.files)
          notCompiling.contains(file.path)
              ? ResultFile(
                  path: file.path,
                  status: FileStatus.notJudged,
                  changed: file.changed,
                )
              : file,
      ],
      compileErrors: compileErrors,
      violations: [
        for (final violation in [...own.violations, ...?second?.violations])
          if (!notCompiling.contains(violation.file)) violation,
      ]..sort(_compare),
      hiddenViolations: own.hiddenViolations,
      suppressions: own.suppressions,
    );
  }

  static int _compare(ResultViolation a, ResultViolation b) {
    final byFile = a.file.compareTo(b.file);
    if (byFile != 0) return byFile;
    final byLine = a.range.startLine.compareTo(b.range.startLine);
    if (byLine != 0) return byLine;
    final byColumn = a.range.startColumn.compareTo(b.range.startColumn);
    return byColumn != 0 ? byColumn : a.rule.compareTo(b.rule);
  }
}
