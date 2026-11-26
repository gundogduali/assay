import 'package:assay/src/configuration/configuration.dart';
import 'package:assay/src/metrics/cognitive_complexity.dart';
import 'package:assay/src/metrics/cyclomatic_complexity.dart';
import 'package:assay/src/metrics/nesting_depth.dart';
import 'package:assay/src/rule_core/resolved_unit.dart';
import 'package:assay/src/rule_core/rule_parameters.dart';
import 'package:assay/src/rules/limits.dart';

/// Reports each function whose cognitive complexity is over the limit: whose
/// flow is harder to follow, read from top to bottom, than the limit allows.
///
/// A function is a top-level function, a method, a getter, a setter, an
/// operator, a constructor that has a body, a local function or a closure.
/// Its cognitive complexity is 0, plus what each break in its flow adds,
/// more the deeper the break stands: an `if`, a conditional expression, a
/// `switch` as a whole, a loop and a catch clause add 1 and their level
/// below the body; an `else if`, an `else`, a `break` or `continue` to a
/// label and each run of `&&` or of `||` add 1. Shorthand such as `??` and
/// `?.`, a `try`, a `finally` and an `assert` add nothing. A function
/// declared inside another one has its own cognitive complexity and adds
/// nothing to the function around it.
///
/// The limit is the rule parameter [max]. The rule gives it no number, a
/// preset does; with no limit the rule reports nothing. A function whose
/// cognitive complexity equals the limit is no violation.
///
/// Each violation covers the name of the function, and for a closure its
/// parameter list, and names the function's cyclomatic complexity and
/// nesting depth besides. It takes over the violations of
/// `max_cyclomatic_complexity` and `max_nesting_depth`, which report the
/// same function at the same place, so that a function over two or three
/// of these limits carries one violation; where this rule does not report
/// a function, those two report it as they always do.
final class MaxCognitiveComplexity extends FunctionLimitRule {
  /// Creates the rule.
  const MaxCognitiveComplexity() : super(max);

  /// The rule parameter that is the limit: the highest cognitive complexity
  /// a function may have.
  static const max = LimitRuleParameter(
    name: 'max',
    description:
        'The highest cognitive complexity a function may have. The rule '
        'gives no number itself: a preset does.',
  );

  @override
  String get name => 'max_cognitive_complexity';

  @override
  Preset get lowestPreset => Preset.strict;

  @override
  String get message =>
      'This function has a higher cognitive complexity than the limit '
      'allows.';

  @override
  String get howToFix =>
      'Leave early where a condition fails and move the deepest part into a '
      'function of its own, so that the function reads from top to bottom.';

  @override
  Set<String> get takesOver => const {
    'max_cyclomatic_complexity',
    'max_nesting_depth',
  };

  @override
  FunctionMetric metricIn(ResolvedUnit unit) => FunctionMetric(
    valueOf: cognitiveComplexityOf,
    messageFor: (value, max) =>
        'This function has a cognitive complexity of $value, which is over '
        'the limit of $max.',
    detailOf: (function) =>
        'its cyclomatic complexity is ${cyclomaticComplexityOf(function)} '
        'and its nesting depth ${nestingDepthOf(function)}',
  );
}
