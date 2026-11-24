import 'dart:io';

/// What runs `assay gate` for the turn end of a session: the judgement of
/// the change since the mark of the session, with its JSON result.
///
/// It is the seam at which the tests judge without the program assay.
abstract interface class GateProgram {
  /// Runs the gate as [request] asks, and returns what came of it.
  Future<GateOutcome> judge(GateRequest request);
}

/// What the turn end asks of a run of the gate.
final class GateRequest {
  /// Creates the request to judge the change of the project at the
  /// directory [projectRoot] since the mark in the file at [mark], with
  /// the full report written to [reportPath], and with the list of
  /// [changes] where the project is in no repository.
  const GateRequest({
    required this.projectRoot,
    required this.mark,
    required this.reportPath,
    this.changes,
  });

  /// The directory of the project, which the gate runs in.
  final String projectRoot;

  /// The path of the mark file of the session, relative to the project
  /// root with forward slashes.
  final String mark;

  /// Where the full report is written, relative to the project root with
  /// forward slashes.
  final String reportPath;

  /// The list of the changes since the mark, as JSON holds it, where git
  /// cannot say what changed: what `assay gate --changes` reads. `null`
  /// where git says it.
  final Map<String, Object?>? changes;
}

/// What came of a run of the gate.
sealed class GateOutcome {
  const GateOutcome();
}

/// The program ran and ended by itself.
final class GateFinished extends GateOutcome {
  /// Creates the outcome of a run that ended with [exitCode], wrote
  /// [result] as its JSON result, or none, and [errors] on standard error.
  const GateFinished({
    required this.exitCode,
    required this.result,
    this.errors = '',
  });

  /// The exit code of the program: 0 where the gate passes, 1 where it
  /// fails, 2 on a configuration error, where it still wrote a result, and
  /// on a usage error, where it wrote none, and 3 where it could not run.
  final int exitCode;

  /// The text of the JSON result, or `null` where none was written.
  final String? result;

  /// What the program wrote on standard error.
  final String errors;
}

/// The program could not be started: it is not where the plugin was told
/// it is.
final class AssayNotStarted extends GateOutcome {
  /// Creates the outcome of a program that could not be started, for
  /// [reason].
  const AssayNotStarted(this.reason);

  /// Why, as the operating system said it.
  final String reason;
}

/// The run was ended because the plugin was asked to end, by [signal]: the
/// request was handed on to the program, and the program has ended.
final class GateEnded extends GateOutcome {
  /// Creates the outcome of a run that [signal] ended.
  const GateEnded(this.signal);

  /// The signal the plugin was asked to end with.
  final ProcessSignal signal;
}
