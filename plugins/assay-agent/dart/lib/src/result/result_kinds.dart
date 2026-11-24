/// The kinds that a JSON result of the gate names by a key: each value of
/// one of them with the key the result schema writes it by.
library;

/// What a judgement covers.
enum ResultScope {
  /// The whole project.
  project('project'),

  /// The changed files: what the gate judges at turn end.
  changed('changed'),

  /// The paths the command was given.
  paths('paths');

  const ResultScope(this.key);

  /// The name of the scope in the result schema.
  final String key;
}

/// Whether a judgement passes.
enum Verdict {
  /// Nothing makes the judgement fail.
  pass('pass'),

  /// At least one [FailureReason] applies.
  fail('fail');

  const Verdict(this.key);

  /// The name of the verdict in the result schema.
  final String key;
}

/// A way in which a judgement fails.
enum FailureReason {
  /// A blocking rule is violated.
  blockingViolation('blocking_violation'),

  /// A file does not compile.
  compileError('compile_error'),

  /// The change under judgement adds entries to the baseline.
  baselineGrowth('baseline_growth'),

  /// The configuration is in error, so nothing is judged.
  configurationError('configuration_error');

  const FailureReason(this.key);

  /// The name of the reason in the result schema.
  final String key;
}

/// Whether rules were applied to a file.
enum FileStatus {
  /// The file compiles and the rules that are on judged it.
  judged('judged'),

  /// The file does not compile, or could not be judged for a reason its
  /// compile errors name.
  notJudged('not_judged');

  const FileStatus(this.key);

  /// The name of the status in the result schema.
  final String key;
}

/// What found a violation.
enum ViolationSource {
  /// A rule of assay, judged by assay's engine.
  assay('assay'),

  /// The standard analysis command: an SDK lint, or a warning of the
  /// analyzer's own.
  sdk('sdk'),

  /// A cross-file check.
  crossFile('cross_file'),

  /// An asset check.
  assets('assets');

  const ViolationSource(this.key);

  /// The name of the source in the result schema.
  final String key;
}

/// Whether a violation fails the gate.
enum Tier {
  /// The violation fails the gate.
  blocking('blocking'),

  /// The violation is reported and fails nothing.
  advisory('advisory');

  const Tier(this.key);

  /// The name of the tier in the result schema.
  final String key;
}

/// How much a suppression covers.
enum SuppressionScope {
  /// The line it is on or the line below it: an `ignore` comment.
  line('line'),

  /// The whole file: an `ignore_for_file` comment.
  file('file');

  const SuppressionScope(this.key);

  /// The name of the scope in the result schema.
  final String key;
}

/// What became of the pass of the cross-file checks in a gate run.
enum CrossFilePass {
  /// The checks ran.
  ran('ran'),

  /// The checks did not run, as under a configuration in error.
  notRun('not_run'),

  /// The checks ran and failed.
  failed('failed');

  const CrossFilePass(this.key);

  /// The name of what became of the pass in the result schema.
  final String key;
}
