import 'package:assay/src/metrics/parameter_count.dart';
import 'package:assay/src/rule_core/resolved_unit.dart';
import 'package:assay/src/rule_core/rule.dart';
import 'package:assay/src/rule_core/rule_parameters.dart';
import 'package:assay/src/rule_core/tier.dart';
import 'package:assay/src/rule_core/violation.dart';
import 'package:assay/src/rules/limits.dart';

/// Reports each function that has more parameters than the limit.
///
/// A function is a top-level function, a method, a getter, a setter, an
/// operator, a constructor that has a body, a local function or a closure.
/// Its parameter count is the number of parameters it declares, positional
/// and named, required and optional. A function declared inside another
/// one has its own parameters, and they are not counted for the function
/// around it.
///
/// The limit is the rule parameter [max]. The rule gives it no number, a
/// preset does; with no limit the rule reports nothing. A function whose
/// parameter count equals the limit is no violation.
///
/// Each violation covers the name of the function, and for a closure its
/// parameter list.
final class MaxParameters extends Rule {
  /// Creates the rule.
  const MaxParameters();

  /// The rule parameter that is the limit: the largest number of parameters
  /// a function may have.
  static const max = LimitRuleParameter(
    name: 'max',
    description:
        'The largest number of parameters a function may have. The rule '
        'gives no number itself: a preset does.',
  );

  @override
  String get name => 'max_parameters';

  @override
  Tier get tier => Tier.advisory;

  @override
  RuleScope get scope => RuleScope.dart;

  @override
  String get message =>
      'This function has more parameters than the limit allows.';

  @override
  String get howToFix =>
      'Pass the values that belong together as one object, or split the '
      'function so that each part needs fewer.';

  @override
  RuleParameterSchema get parameterSchema => const RuleParameterSchema([max]);

  @override
  List<Violation> violationsIn(ResolvedUnit unit, RuleParameters parameters) =>
      functionsOverLimit(
        rule: this,
        unit: unit,
        limit: parameters.valueOf(max),
        metric: FunctionMetric(
          valueOf: parameterCountOf,
          messageFor: (value, max) =>
              'This function has '
              '${counted(value, 'parameter', 'parameters')}, which is over '
              'the limit of $max.',
        ),
      );
}
