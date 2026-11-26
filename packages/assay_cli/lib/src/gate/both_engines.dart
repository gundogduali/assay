import 'package:assay/assay.dart';
import 'package:assay_cli/src/baseline/baseline_matching.dart';
import 'package:assay_cli/src/engine/engine.dart';
import 'package:assay_cli/src/gate/whole_project_pass.dart';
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
  /// judged; of a change, which [touched] says the files of.
  const FilesToJudge(this.files, {this.notJudged = const [], this.touched});

  /// The files the engines are run on.
  final List<String> files;

  /// Why each file that no engine could be run on is not judged.
  final List<CompileError> notJudged;

  /// Whether the change the files are of touched the file at a path, of
  /// whatever kind, relative to the project root, or `null` where they are
  /// of no change: the project-file checks that judge each of their files
  /// apart read only those it touched.
  final bool Function(String path)? touched;
}

/// The two engines of the gate, run side by side on a project:
/// assay's own engine for assay's rules, and the standard analysis command
/// for the SDK lints and the compile errors; and where a command asks for
/// them, the whole-project checks, the cross-file and the project-file
/// checks, in assay's engine.
///
/// The gate judges with them, and so do the commands that maintain the
/// baseline, which holds the violations of both and the results of the
/// whole-project checks.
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
  /// on the whole project, or on the files of [only]. Where [command] runs
  /// the cross-file checks, they run on the whole project as well, unless
  /// the configuration switches every one of them off; and so do the
  /// project-file checks where [command] runs them, unless it switches
  /// every one of them off (see [WholeProjectPass.askedBy]).
  ///
  /// No engine is run under a configuration in error, where nothing can be
  /// judged reliably, and neither engine where [only] holds no file: both
  /// take no file to mean the whole project. The whole-project checks
  /// still run then: a change that deleted a file, or that changed only
  /// the manifest of the app, is a change to the whole project.
  ///
  /// The whole-project checks run in assay's own engine, once it has
  /// judged, the cross-file checks on the analysis it made: the libraries
  /// it resolved, and every library they depend on, are not read anew. So
  /// they run side by side as two: the standard analysis command in its
  /// own process, and assay's engine with the whole-project checks after
  /// it in this one.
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
    final judging = _Judging(Engine(rules: rules), project, configuration);
    final files = only?.files;
    final resultConfiguration = judging.engine.configurationOf(
      project,
      configuration,
      otherConfigurationErrors: command.otherConfigurationErrors,
    );
    final pass = WholeProjectPass.askedBy(command, configuration);
    if (resultConfiguration.errors.isNotEmpty) {
      return BothEnginesRun._notRun(command, resultConfiguration, only);
    }
    if (files != null && files.isEmpty) {
      return BothEnginesRun._notRun(
        command,
        resultConfiguration,
        only,
        wholeProject: pass == null
            ? null
            : await judging.wholeProject(pass, touched: only?.touched),
      );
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
    await Future<void>.delayed(.zero);
    final own = await _judgedOrStopped(
      started,
      () => judging.ownEngine(
        command,
        files: files,
        pass: pass,
        touched: only?.touched,
      ),
    );
    return BothEnginesRun._ofBoth(
      own,
      await started.outcome,
      notJudged: only?.notJudged ?? const [],
    );
  }

  /// What [judging], the judgement of assay's own engine, gives, while the
  /// standard analysis command [started] runs.
  ///
  /// When the judgement fails, nobody will read what the command reports.
  /// It is not left to run on to its time limit: it is ended, with every
  /// process it started, and what the engine threw is what the run ends
  /// with.
  static Future<_OwnEngineRun> _judgedOrStopped(
    SecondEngineRun started,
    Future<_OwnEngineRun> Function() judging,
  ) async {
    try {
      return await judging();
    } on Object {
      await started.stop();
      rethrow;
    }
  }
}

/// What assay's own engine found, how long that took, and what the
/// whole-project checks found after it, where they ran.
typedef _OwnEngineRun = ({
  AssayResult own,
  Duration took,
  WholeProjectRun? wholeProject,
});

/// A judgement of [project] under [configuration] by assay's own
/// [engine], with the whole-project checks after it where they are asked
/// for.
final class _Judging {
  _Judging(this.engine, this.project, this.configuration);

  final Engine engine;
  final Project project;
  final Configuration configuration;

  /// What the engine finds for [command] in [files], or in the whole
  /// project where there are none, and how long that took; and then what
  /// the whole-project checks of [pass] find, where there is one, on the
  /// change whose files [touched] says, if any.
  Future<_OwnEngineRun> ownEngine(
    JudgingCommand command, {
    required List<String>? files,
    required WholeProjectPass? pass,
    required bool Function(String path)? touched,
  }) async {
    final watch = Stopwatch()..start();
    final own = await engine.judge(
      project,
      configuration,
      paths: [
        for (final file in files ?? const <String>[])
          project.absolutePath(file),
      ],
      command: command,
    );
    final took = watch.elapsed;
    return (
      own: own,
      took: took,
      wholeProject: pass == null
          ? null
          : await wholeProject(pass, touched: touched),
    );
  }

  /// What the whole-project checks of [pass] find, on the change whose
  /// files [touched] says, if any.
  Future<WholeProjectRun> wholeProject(
    WholeProjectPass pass, {
    bool Function(String path)? touched,
  }) => pass.run(engine, project, configuration, touched: touched);
}

/// What the two engines found in one run.
final class BothEnginesRun {
  BothEnginesRun._({
    required this.own,
    this.second,
    this.ownEngine = .zero,
    this.notJudged = const [],
    this.wholeProject,
  });

  /// What a run found in which neither engine was run, for [command] under
  /// [configuration]: the result of a judgement of no file, why each file
  /// of [only] that no engine could be run on is not judged, and what the
  /// whole-project checks found where they ran all the same,
  /// [wholeProject].
  BothEnginesRun._notRun(
    JudgingCommand command,
    ResultConfiguration configuration,
    FilesToJudge? only, {
    WholeProjectRun? wholeProject,
  }) : this._(
         notJudged: only?.notJudged ?? const [],
         own: AssayResult.ofNoFile(
           command: command.name,
           scope: ResultScope.project,
           configuration: configuration,
         ),
         wholeProject: wholeProject,
       );

  /// What the two engines found: [judged] is what assay's own engine
  /// found, how long that took and what the whole-project checks found
  /// after it, and [second] what the standard analysis command gave.
  ///
  /// Throws [second] when it is the failure of the command: nothing is
  /// known then of the files the command was run on.
  factory BothEnginesRun._ofBoth(
    _OwnEngineRun judged,
    SecondEngineOutcome second, {
    required List<CompileError> notJudged,
  }) => switch (second) {
    SecondEngineFailure() => throw second,
    SecondEngineResult() => BothEnginesRun._(
      own: judged.own,
      second: second,
      ownEngine: judged.took,
      notJudged: notJudged,
      wholeProject: judged.wholeProject,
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

  /// What the whole-project checks found, or `null` where none ran: none
  /// was asked for, or the configuration switches off every check of the
  /// kinds asked for. A kind that did not run is `null` in it.
  final WholeProjectRun? wholeProject;

  /// Whether the engines were run. They were not under a configuration in
  /// error, nor on no file.
  bool get ran => second != null;

  /// Whether an engine of the run is responsible for a rule, switched on
  /// or not: what a run tells the baseline of each rule by its name. Where
  /// the engines [ran] one of them is, whatever the name but that of a
  /// whole-project check: assay's own engine for the rules of assay, and
  /// the standard analysis command for every other name, which is an SDK
  /// lint or a warning of the analyzer's own. A cross-file or project-file
  /// check judges the whole project or nothing, which [forTheBaseline]
  /// says.
  bool judgesRule(String rule) =>
      ran && !WholeProjectPass.checkNames.contains(rule);

  /// The run as far as a baseline is concerned, for [analysis], the
  /// merged result of the run, in a project in which [goneFiles] are the
  /// files the baseline names that are gone: the violations of both
  /// engines and the results of the whole-project checks, the files the
  /// engines judged, and the checks that ran on the whole project.
  BaselineRun forTheBaseline(
    AssayResult analysis, {
    required Iterable<String> goneFiles,
  }) => BaselineRun(
    violations: [
      for (final violation in [
        ...analysis.violations,
        ...?wholeProject?.violations,
      ])
        violation.fingerprint,
    ],
    judgedFiles: [
      for (final file in analysis.files)
        if (file.status == FileStatus.judged) file.path,
    ],
    goneFiles: goneFiles,
    judgesRule: judgesRule,
    checkedEverywhere: wholeProject?.checksThatRan ?? const {},
    notChecked: wholeProject?.notChecked ?? const {},
  );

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
          if (notCompiling.contains(file.path))
            ResultFile(
              path: file.path,
              status: FileStatus.notJudged,
              changed: file.changed,
            )
          else
            file,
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
