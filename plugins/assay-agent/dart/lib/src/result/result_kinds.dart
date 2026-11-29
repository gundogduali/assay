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

  /// An advisory rule is violated where the project's
  /// `assay.gate.fail_on_advisory` asks the gate to fail on an advisory
  /// violation as it does on a blocking one: at turn end one in a changed
  /// file.
  advisoryViolation('advisory_violation'),

  /// A file does not compile.
  compileError('compile_error'),

  /// The change under judgement adds entries to the baseline.
  baselineGrowth('baseline_growth'),

  /// The configuration is in error, so nothing is judged.
  configurationError('configuration_error'),

  /// A condition of the gate under `assay.gate` is not met, as a minimum of
  /// the line coverage. The gate judges one only where it is asked to, as
  /// in continuous integration, and never at turn end.
  gateCondition('gate_condition');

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
  assets('assets'),

  /// A project-file check: of a file that is no Dart source and that the
  /// app ships or is built with, such as the Android manifest.
  projectFile('project_file');

  const ViolationSource(this.key);

  /// The name of the source in the result schema.
  final String key;

  /// Whether a violation of this source is a whole-project result rather
  /// than one of a changed file: a result of a cross-file check or of a
  /// project-file check, which never fails the gate and which the
  /// baseline takes out of the message at turn end as well.
  bool get isWholeProject => this == crossFile || this == projectFile;
}

/// Whether a violation fails the gate.
enum Tier {
  /// The violation fails the gate.
  blocking('blocking'),

  /// The violation is reported and fails nothing, unless the project's
  /// `assay.gate.fail_on_advisory` asks the gate to fail on it.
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

/// What a coverage-ignore comment takes out of the line coverage: the word
/// after `coverage:ignore-` in it.
enum CoverageIgnoreKind {
  /// The line it is on.
  line('line'),

  /// The lines from it to the comment that ends the region.
  start('start'),

  /// The end of a region that a `start` comment began.
  end('end'),

  /// The whole file.
  file('file');

  const CoverageIgnoreKind(this.key);

  /// The name of the kind in the result schema.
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
