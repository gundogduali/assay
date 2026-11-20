/// The exit codes of the commands that judge.
abstract final class ExitCodes {
  /// The judgement passes.
  static const pass = 0;

  /// The judgement fails.
  static const fail = 1;

  /// The configuration is in error, or the command was used wrongly.
  static const configurationOrUsageError = 2;

  /// assay could not run.
  static const couldNotRun = 3;
}
