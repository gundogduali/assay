import 'package:assay_cli/src/result/result.dart';
import 'package:assay_cli/src/result/verdict.dart';

/// The exit codes of the commands that judge.
abstract final class ExitCodes {
  /// The judgement passes.
  static const pass = 0;

  /// The judgement fails.
  static const fail = 1;

  /// The configuration is in error, or the command was used wrongly.
  static const configurationOrUsageError = 2;

  /// assay could not run, or could not write a report file it was asked
  /// for, or wrote a file of the project and could not say so because
  /// standard output is closed.
  static const couldNotRun = 3;

  /// The exit code of a command that judged and found [result]: the one of a
  /// configuration error when the configuration is in error, and else the
  /// one of the verdict.
  static int of(AssayResult result) {
    if (result.failedBecause.contains(FailureReason.configurationError)) {
      return configurationOrUsageError;
    }
    return switch (result.verdict) {
      Verdict.pass => pass,
      Verdict.fail => fail,
    };
  }
}
