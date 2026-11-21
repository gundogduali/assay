import 'dart:io';

import 'package:assay/assay.dart';
import 'package:assay_cli/src/engine/engine.dart';
import 'package:assay_cli/src/gate/gate_decision.dart';
import 'package:assay_cli/src/gate/gate_reports.dart';
import 'package:assay_cli/src/project/project.dart';
import 'package:assay_cli/src/result/result.dart';
import 'package:assay_cli/src/second_engine/second_engine.dart';
import 'package:meta/meta.dart';

/// The gate, run on a project: what ties the two engines, the decision and
/// the full report together.
///
/// A run judges with both engines side by side: assay's own
/// engine for assay's rules, and the standard analysis command, called
/// once, for the SDK lints and the compile errors. It merges what the two
/// found, decides, and writes the full report under `.dart_tool/assay/`.
/// It edits no source file and applies no fix.
///
/// A run that could not judge never passes. It throws the
/// [SecondEngineFailure] of a standard analysis command that could not be
/// run or did not end within its time limit.
final class Gate {
  /// Creates the gate that judges with [rules] and with the second engine
  /// that [secondEngine] makes for them.
  Gate({
    required this.rules,
    required SecondEngine Function(RuleRegistry rules) secondEngine,
  }) : _secondEngine = secondEngine;

  /// The name of the command a result of the gate names.
  static const command = 'gate';

  /// The rules of assay the gate judges with.
  final RuleRegistry rules;

  final SecondEngine Function(RuleRegistry rules) _secondEngine;

  /// The project judgement: judges every file of [project] with both
  /// engines. It is the judgement of CI.
  Future<GateRun> judgeProject(Project project) async {
    final total = Stopwatch()..start();
    final configuration = project.readConfiguration(rules);
    final judged = await _judged(project, configuration);
    return _decided(
      project,
      judged,
      total,
      (analysis) => GateInput(
        scope: ResultScope.project,
        analysis: analysis,
        reportPath: GateReports.pathOf(scope: ResultScope.project),
        // No baseline is given: the gate does not consult the baseline
        // yet, so every blocking violation fails the project judgement,
        // also one that the baseline file of the project holds. What the
        // baseline says of the violations goes in here as `baseline`.
      ),
    );
  }

  /// Runs both engines on [project] under [configuration] and merges what
  /// they found: on the whole project, or on [files] only, each a path
  /// relative to the project root with forward slashes.
  ///
  /// No engine is run under a configuration in error, where nothing can be
  /// judged reliably, and none where [files] is empty: both engines take no
  /// file to mean the whole project.
  Future<_Judged> _judged(
    Project project,
    Configuration configuration, {
    List<String>? files,
  }) async {
    final engine = Engine(rules: rules);
    if (configuration.errors.isNotEmpty || (files != null && files.isEmpty)) {
      return _Judged(
        own: AssayResult(
          command: command,
          scope: ResultScope.project,
          configuration: engine.configurationOf(project, configuration),
          files: const [],
          compileErrors: const [],
          violations: const [],
          hiddenViolations: const [],
          suppressions: const [],
        ),
      );
    }

    // Side by side: the standard analysis command runs in a process of its
    // own while assay's engine judges in this one, so the wait is the
    // longer of the two.
    final started = _secondEngine(rules).judge(project, files: files);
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
    final ownEngine = watch.elapsed;
    final second = await started;
    return switch (second) {
      // Nothing is known of the files the command was run on.
      SecondEngineFailure() => throw second,
      SecondEngineResult() => _Judged(
        own: own,
        second: second,
        ownEngine: ownEngine,
      ),
    };
  }

  /// Decides the gate for what [judged] holds, with the input that [input]
  /// makes of the merged analysis result, and writes the full report.
  GateRun _decided(
    Project project,
    _Judged judged,
    Stopwatch total,
    GateInput Function(AssayResult analysis) input,
  ) {
    final watch = Stopwatch()..start();
    final outcome = decideGate(input(judged.merged()));
    final timings = GateTimings(
      ownEngine: judged.ownEngine,
      secondEngine: judged.second?.duration ?? Duration.zero,
      merge: watch.elapsed,
      total: total.elapsed,
    );
    String? reportFailure;
    try {
      GateReports(project.root).write(outcome, closing: '${timings.text}\n');
    } on FileSystemException catch (exception) {
      final cause = exception.osError?.message ?? '';
      reportFailure =
          'assay could not write the full report to `${outcome.reportPath}`: '
          '${exception.message}${cause.isEmpty ? '' : ' ($cause)'}.';
    }
    return GateRun(
      outcome: outcome,
      timings: timings,
      reportFailure: reportFailure,
    );
  }
}

/// What the two engines found in one run of the gate.
final class _Judged {
  _Judged({required this.own, this.second, this.ownEngine = Duration.zero});

  /// What assay's own engine found, or the result of a judgement of no
  /// file.
  final AssayResult own;

  /// What the standard analysis command reported, or `null` when it was not
  /// run.
  final SecondEngineResult? second;

  /// How long assay's own engine took.
  final Duration ownEngine;

  /// The merged analysis result. The violations of assay's rules are those
  /// of assay's own engine, and what the second engine returns is added:
  /// it has dropped assay's rule names and what the command wrote twice.
  /// The violations are in the order of their files and in source order in
  /// each. A compile error that both engines report is in it twice; the
  /// decision counts it once.
  AssayResult merged() => AssayResult(
    command: own.command,
    scope: own.scope,
    configuration: own.configuration,
    files: own.files,
    compileErrors: [...own.compileErrors, ...?second?.compileErrors],
    violations: [...own.violations, ...?second?.violations]..sort(_compare),
    hiddenViolations: own.hiddenViolations,
    suppressions: own.suppressions,
  );

  static int _compare(ResultViolation a, ResultViolation b) {
    final byFile = a.file.compareTo(b.file);
    if (byFile != 0) return byFile;
    final byLine = a.range.startLine.compareTo(b.range.startLine);
    if (byLine != 0) return byLine;
    final byColumn = a.range.startColumn.compareTo(b.range.startColumn);
    return byColumn != 0 ? byColumn : a.rule.compareTo(b.rule);
  }
}

/// What one run of the gate gave.
@immutable
final class GateRun {
  /// Creates the record of a run.
  const GateRun({
    required this.outcome,
    required this.timings,
    this.reportFailure,
  });

  /// What the gate decided: the result, the message and the path of the
  /// full report.
  final GateOutcome outcome;

  /// How long the parts of the run took.
  final GateTimings timings;

  /// What to tell the person when the full report could not be written, or
  /// `null` when it was written.
  final String? reportFailure;
}

/// The gate's own timings of one run: what the full report closes with, so
/// that the latency of the gate can be tracked.
@immutable
final class GateTimings {
  /// Creates the timings of a run.
  const GateTimings({
    required this.ownEngine,
    required this.secondEngine,
    required this.merge,
    required this.total,
  });

  /// How long assay's own engine took.
  final Duration ownEngine;

  /// How long the second engine took: the standard analysis command, from
  /// its start to its report.
  final Duration secondEngine;

  /// How long merging and deciding took.
  final Duration merge;

  /// How long the run took as a whole, up to the writing of the full
  /// report. The two engines run side by side, so it is about the longer
  /// of the two and not their sum.
  final Duration total;

  /// The timings in one line.
  String get text =>
      "Timings: assay's engine ${_seconds(ownEngine)} * standard analysis "
      'command ${_seconds(secondEngine)} * merge ${_seconds(merge)} * '
      'total ${_seconds(total)}';

  static String _seconds(Duration time) =>
      '${(time.inMilliseconds / Duration.millisecondsPerSecond).toStringAsFixed(1)} s';
}
