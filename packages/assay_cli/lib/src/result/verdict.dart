/// Whether a judgement passes.
enum Verdict {
  /// Nothing makes the judgement fail.
  pass,

  /// At least one [FailureReason] applies.
  fail,
}

/// A way in which a judgement fails.
enum FailureReason {
  /// A blocking rule is violated.
  blockingViolation('blocking_violation'),

  /// An advisory rule is violated where `assay.gate.fail_on_advisory` asks
  /// the gate to fail on an advisory violation as it does on a blocking
  /// one. Only the gate judges one.
  advisoryViolation('advisory_violation'),

  /// A file does not compile.
  compileError('compile_error'),

  /// The change under judgement adds entries to the baseline. Only the gate
  /// on a change fails in this way.
  baselineGrowth('baseline_growth'),

  /// The configuration is in error, so nothing is judged.
  configurationError('configuration_error'),

  /// A condition of the gate under `assay.gate` is not met. Only the gate
  /// judges one.
  gateCondition('gate_condition');

  const FailureReason(this.key);

  /// The name of the reason in the result schema.
  final String key;
}

/// What a judgement covers.
enum ResultScope {
  /// The whole project.
  project('project'),

  /// The changed files: what the gate judges on a change.
  changed('changed'),

  /// The paths the command was given.
  paths('paths');

  const ResultScope(this.key);

  /// The name of the scope in the result schema.
  final String key;
}
