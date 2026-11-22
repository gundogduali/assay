import 'package:assay/src/metrics/function_length.dart';
import 'package:assay/src/rule_core/resolved_unit.dart';
import 'package:assay/src/rule_core/rule.dart';
import 'package:assay/src/rule_core/rule_parameters.dart';
import 'package:assay/src/rule_core/tier.dart';
import 'package:assay/src/rule_core/violation.dart';
import 'package:assay/src/rules/limits.dart';

/// Reports each function that has more lines of code than the limit.
///
/// A function is a top-level function, a method, a getter, a setter, an
/// operator, a constructor that has a body, a local function or a closure.
/// Its length is the number of lines of its body that carry code, from the
/// opening brace or the arrow to the end of the body: a blank line and a
/// line that holds only a comment are not counted. The lines of a function
/// declared inside another one are lines of both.
///
/// The limit is the rule parameter [max]. The rule gives it no number, a
/// preset does; with no limit the rule reports nothing. A function whose
/// length equals the limit is no violation.
///
/// Each violation covers the name of the function, and for a closure its
/// parameter list.
final class MaxFunctionLength extends Rule {
  /// Creates the rule.
  const MaxFunctionLength();

  /// The rule parameter that is the limit: the largest number of lines of
  /// code a function may have.
  static const max = LimitRuleParameter(
    name: 'max',
    description:
        'The largest number of lines of code a function may have. The rule '
        'gives no number itself: a preset does.',
  );

  @override
  String get name => 'max_function_length';

  @override
  Tier get tier => Tier.advisory;

  @override
  RuleScope get scope => RuleScope.dart;

  @override
  String get message =>
      'This function has more lines of code than the limit allows.';

  @override
  String get howToFix =>
      'Move a part of the function that does one thing into a function of '
      'its own and call it here.';

  @override
  RuleParameterSchema get parameterSchema => const RuleParameterSchema([max]);

  @override
  List<Violation> violationsIn(ResolvedUnit unit, RuleParameters parameters) =>
      functionsOverLimit(
        rule: this,
        unit: unit,
        limit: parameters.valueOf(max),
        metric: FunctionMetric(
          valueOf: (function) => functionLengthOf(function, unit.lineInfo),
          messageFor: (value, max) =>
              'This function has ${counted(value, 'line', 'lines')} of code, '
              'which is over the limit of $max.',
        ),
      );
}
