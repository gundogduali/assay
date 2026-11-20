/// The consequence class of a rule.
///
/// A rule's tier belongs to the rule: no preset and no project setting changes
/// it.
enum Tier {
  /// The tier of a blocking rule: its violations make the gate fail.
  blocking,

  /// The tier of an advisory rule: its violations are reported but never make
  /// the gate fail.
  advisory,
}

/// The kind of code a rule applies to.
enum RuleScope {
  /// The rule applies to any Dart code.
  dart,

  /// The rule applies to code that uses Flutter, and stays silent elsewhere.
  flutter,
}
