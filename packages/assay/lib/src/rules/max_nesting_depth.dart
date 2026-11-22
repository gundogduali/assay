import 'package:assay/src/metrics/nesting_depth.dart';
import 'package:assay/src/rule_core/resolved_unit.dart';
import 'package:assay/src/rule_core/rule.dart';
import 'package:assay/src/rule_core/rule_parameters.dart';
import 'package:assay/src/rule_core/tier.dart';
import 'package:assay/src/rule_core/violation.dart';
import 'package:assay/src/rules/limits.dart';

/// Reports each function that nests its control flow deeper than the limit.
///
/// A function is a top-level function, a method, a getter, a setter, an
/// operator, a constructor that has a body, a local function or a closure.
/// Its nesting depth is the largest number of control-flow statements that
/// stand one inside the other in its body: `if`, `for`, `while`, `do`,
/// `switch` and `try`. An `else if` is at the depth of the `if` it
/// continues. A function declared inside another one adds no level, and
/// its statements are its own: they are not counted for the function around
/// it.
///
/// The limit is the rule parameter [max]. The rule gives it no number, a
/// preset does; with no limit the rule reports nothing. A function whose
/// nesting depth equals the limit is no violation.
///
/// Each violation covers the name of the function, and for a closure its
/// parameter list.
final class MaxNestingDepth extends Rule {
  /// Creates the rule.
  const MaxNestingDepth();

  /// The rule parameter that is the limit: the largest nesting depth a
  /// function may have.
  static const max = LimitRuleParameter(
    name: 'max',
    description:
        'The largest number of control-flow statements that may stand one '
        'inside the other in a function. The rule gives no number itself: '
        'a preset does.',
  );

  @override
  String get name => 'max_nesting_depth';

  @override
  Tier get tier => Tier.advisory;

  @override
  RuleScope get scope => RuleScope.dart;

  @override
  String get message =>
      'This function nests its control flow deeper than the limit allows.';

  @override
  String get howToFix =>
      'Leave early where a condition fails instead of nesting what follows '
      'inside it, or move the inner statements into a function of their own.';

  @override
  RuleParameterSchema get parameterSchema => const RuleParameterSchema([max]);

  @override
  List<Violation> violationsIn(ResolvedUnit unit, RuleParameters parameters) =>
      functionsOverLimit(
        rule: this,
        unit: unit,
        limit: parameters.valueOf(max),
        metric: FunctionMetric(
          valueOf: nestingDepthOf,
          messageFor: (value, max) =>
              'This function nests its control flow '
              '${counted(value, 'level', 'levels')} deep, which is over the '
              'limit of $max.',
        ),
      );
}
