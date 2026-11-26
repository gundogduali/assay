import 'package:analyzer/source/source_range.dart';
import 'package:assay/src/metrics/function_syntax.dart';
import 'package:assay/src/rule_core/resolved_unit.dart';
import 'package:assay/src/rule_core/rule.dart';
import 'package:assay/src/rule_core/rule_parameters.dart';
import 'package:assay/src/rule_core/tier.dart';
import 'package:assay/src/rule_core/violation.dart';
import 'package:meta/meta.dart';

/// A metric of a function that a rule limits: how a function is measured,
/// and what a violation says of a value that is over the limit.
@immutable
final class FunctionMetric {
  /// Creates the metric that [valueOf] measures and [messageFor] reports,
  /// with what [detailOf] says of the function besides where it is given.
  const FunctionMetric({
    required this.valueOf,
    required this.messageFor,
    this.detailOf,
  });

  /// Measures a function.
  final int Function(FunctionSyntax function) valueOf;

  /// What a violation says: one sentence, ending in a period, that names
  /// the measured value and the limit, `max`.
  final String Function(int value, int max) messageFor;

  /// What a violation says of the function besides, such as the values of
  /// other metrics of it: a clause that follows the sentence of
  /// [messageFor] after a semicolon. Without it, a violation says that
  /// sentence alone.
  final String Function(FunctionSyntax function)? detailOf;
}

/// A rule that limits a metric of each function: advisory, of Dart source,
/// with one rule parameter, [limit], to which a preset gives its number.
/// Its violations are those of [functionsOverLimit].
abstract base class FunctionLimitRule extends Rule {
  /// Creates the rule whose rule parameter [limit] is the limit.
  const FunctionLimitRule(this.limit);

  /// The rule parameter that is the limit.
  final LimitRuleParameter limit;

  /// The metric that the rule limits, of the functions of [unit].
  FunctionMetric metricIn(ResolvedUnit unit);

  @override
  Tier get tier => Tier.advisory;

  @override
  RuleScope get scope => RuleScope.dart;

  @override
  RuleParameterSchema get parameterSchema => RuleParameterSchema([limit]);

  @override
  List<Violation> violationsIn(ResolvedUnit unit, RuleParameters parameters) =>
      functionsOverLimit(
        rule: this,
        unit: unit,
        limit: parameters.valueOf(limit),
        metric: metricIn(unit),
      );
}

/// The violations of [rule], a rule that limits [metric], in [unit]: one
/// for each function whose value is over [limit], in source order. A value
/// equal to the limit is no violation, and with no limit there is none at
/// all.
///
/// A violation covers the name of its function; a closure has none and is
/// covered at its parameter list.
List<Violation> functionsOverLimit({
  required Rule rule,
  required ResolvedUnit unit,
  required Limit limit,
  required FunctionMetric metric,
}) {
  final max = limit.max;
  if (max == null) return const [];
  return [
    for (final function in functionsOf(unit.unit))
      if (metric.valueOf(function) case final value
          when limit.isPassedBy(value))
        Violation(
          rule: rule.name,
          file: unit.path,
          range: _rangeOf(unit, function.nameRange),
          message: _messageOf(metric, function, value: value, max: max),
          howToFix: rule.howToFix,
        ),
  ];
}

/// What a violation of [metric] at [function] says, where its value is
/// [value] and the limit [max]: the sentence of the metric, with the detail
/// of the metric, where it has one, before the closing period.
String _messageOf(
  FunctionMetric metric,
  FunctionSyntax function, {
  required int value,
  required int max,
}) {
  final sentence = metric.messageFor(value, max);
  final detail = metric.detailOf?.call(function);
  if (detail == null) return sentence;
  return '${sentence.substring(0, sentence.length - 1)}; $detail.';
}

/// [count] with the word for what is counted: [one] for exactly one of
/// them, [many] otherwise.
String counted(int count, String one, String many) =>
    count == 1 ? '1 $one' : '$count $many';

ViolationRange _rangeOf(ResolvedUnit unit, SourceRange range) {
  final start = unit.lineInfo.getLocation(range.offset);
  final end = unit.lineInfo.getLocation(range.end);
  return ViolationRange(
    startLine: start.lineNumber,
    startColumn: start.columnNumber,
    endLine: end.lineNumber,
    endColumn: end.columnNumber,
  );
}
