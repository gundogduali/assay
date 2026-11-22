import 'package:assay/src/metrics/cyclomatic_complexity.dart';
import 'package:assay/src/rule_core/resolved_unit.dart';
import 'package:assay/src/rule_core/rule.dart';
import 'package:assay/src/rule_core/rule_parameters.dart';
import 'package:assay/src/rule_core/tier.dart';
import 'package:assay/src/rule_core/violation.dart';
import 'package:assay/src/rules/limits.dart';

/// Reports each function whose cyclomatic complexity is over the limit.
///
/// A function is a top-level function, a method, a getter, a setter, an
/// operator, a constructor that has a body, a local function or a closure.
/// Its cyclomatic complexity is 1, plus one for each branch point in it: an
/// `if`, a loop, a `case`, a catch clause, a conditional expression, and
/// each `&&`, `||` and `??`. The branch points of a function declared
/// inside another one are its own and are not counted for the function
/// around it.
///
/// The limit is the rule parameter [max]. The rule gives it no number, a
/// preset does; with no limit the rule reports nothing. A function whose
/// complexity equals the limit is no violation.
///
/// Each violation covers the name of the function, and for a closure its
/// parameter list.
final class MaxCyclomaticComplexity extends Rule {
  /// Creates the rule.
  const MaxCyclomaticComplexity();

  /// The rule parameter that is the limit: the highest cyclomatic
  /// complexity a function may have.
  static const max = LimitRuleParameter(
    name: 'max',
    description:
        'The highest cyclomatic complexity a function may have. The rule '
        'gives no number itself: a preset does.',
  );

  @override
  String get name => 'max_cyclomatic_complexity';

  @override
  Tier get tier => Tier.advisory;

  @override
  RuleScope get scope => RuleScope.dart;

  @override
  String get message =>
      'This function has a higher cyclomatic complexity than the limit '
      'allows.';

  @override
  String get howToFix =>
      'Move a group of its decisions into a function of its own, so that '
      'each function decides less.';

  @override
  RuleParameterSchema get parameterSchema => const RuleParameterSchema([max]);

  @override
  List<Violation> violationsIn(ResolvedUnit unit, RuleParameters parameters) =>
      functionsOverLimit(
        rule: this,
        unit: unit,
        limit: parameters.valueOf(max),
        metric: FunctionMetric(
          valueOf: cyclomaticComplexityOf,
          messageFor: (value, max) =>
              'This function has a cyclomatic complexity of $value, which is '
              'over the limit of $max.',
        ),
      );
}
