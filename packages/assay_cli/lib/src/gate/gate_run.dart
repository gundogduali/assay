import 'package:assay_cli/src/gate/gate_decision.dart';
import 'package:meta/meta.dart';

/// Nothing says what the change under judgement is, so the judgement of
/// the changed files has nothing to judge. It is never taken for a change without a
/// changed file: that would pass.
@immutable
final class NoChangeToJudge implements Exception {
  /// Creates the exception; [why] says what is missing, as the end of a
  /// sentence.
  const NoChangeToJudge(this.why);

  /// What is missing.
  final String why;

  @override
  String toString() => why;
}

/// What one run of the gate gave.
@immutable
final class GateRun {
  /// Creates the record of a run.
  const GateRun({
    required this.outcome,
    required this.timings,
    this.notes = const [],
    this.warnings = const [],
    this.reportFailure,
    this.baselineFailure,
  });

  /// What the gate decided: the result and the path of the full report.
  final GateOutcome outcome;

  /// How long the parts of the run took.
  final GateTimings timings;

  /// What a person is told of the run besides its result, each a sentence
  /// or two of plain text: where the changed files came from. The full
  /// report closes with them and the timings.
  final List<String> notes;

  /// What the person is warned of, each one line for standard error. A
  /// warning changes no verdict.
  final List<String> warnings;

  /// What to tell the person when the full report could not be written, or
  /// `null` when it was written.
  final String? reportFailure;

  /// What to tell the person when the run could not remove from the
  /// baseline file the entries that no longer match, or `null`: the file
  /// was written, or the run had nothing to remove. Nothing was removed
  /// then, and the result says so.
  final String? baselineFailure;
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
    this.crossFilePass,
    this.projectFileChecks,
  });

  /// How long assay's own engine took.
  final Duration ownEngine;

  /// How long the cross-file checks took on the whole project, in assay's
  /// own engine after it judged, or `null` where they did not run.
  final Duration? crossFilePass;

  /// How long the project-file checks took, in assay's own engine after it
  /// judged, or `null` where they did not run.
  final Duration? projectFileChecks;

  /// How long the second engine took: the standard analysis command, from
  /// the call that starts it to the moment its report is read. The report
  /// is read when assay's own engine lets go of the event loop, so this is
  /// never much less than [ownEngine], however early the command ended.
  final Duration secondEngine;

  /// How long merging and deciding took.
  final Duration merge;

  /// How long the run took as a whole, up to the writing of the full
  /// report. The standard analysis command runs beside assay's engine and
  /// the whole-project checks, so it is about the longer of the two and
  /// not their sum.
  final Duration total;

  /// The timings in one line.
  String get text => [
    "Timings: assay's engine ${_seconds(ownEngine)}",
    switch (crossFilePass) {
      final took? => 'cross-file pass ${_seconds(took)}',
      null => 'cross-file pass not run',
    },
    switch (projectFileChecks) {
      final took? => 'project-file checks ${_seconds(took)}',
      null => 'project-file checks not run',
    },
    'standard analysis command ${_seconds(secondEngine)}',
    'merge ${_seconds(merge)}',
    'total ${_seconds(total)}',
  ].join(' * ');

  static String _seconds(Duration time) =>
      '${(time.inMilliseconds / Duration.millisecondsPerSecond).toStringAsFixed(1)} s';
}
