/// A gate program for the tests: it answers each run with the outcome it
/// is given, and keeps what it was asked.
library;

import 'dart:io';

import 'package:assay_agent/assay_agent.dart';

import 'files.dart';

/// A gate program that answers every run with [outcome], which a test can
/// change between runs.
final class FakeGate implements GateProgram {
  /// Creates the gate that answers with [outcome].
  FakeGate(this.outcome);

  /// A gate whose runs end with [exitCode] and the JSON result in the file
  /// [golden] of `test/goldens/`, a path with forward slashes.
  FakeGate.finding(String golden, {int exitCode = 0})
    : outcome = finished(golden, exitCode: exitCode);

  /// The outcome of a run that ended with [exitCode] and wrote the JSON
  /// result in the file [golden] of `test/goldens/`.
  static GateFinished finished(String golden, {int exitCode = 0}) =>
      GateFinished(
        exitCode: exitCode,
        result: File(
          pathIn(Directory.current.path, 'test/goldens/$golden'),
        ).readAsStringSync(),
      );

  /// What the next run gives.
  GateOutcome outcome;

  /// The requests of the runs, in their order.
  final requests = <GateRequest>[];

  @override
  Future<GateOutcome> judge(GateRequest request) async {
    requests.add(request);
    return outcome;
  }
}
