import 'package:analyzer/source/source_range.dart';
import 'package:assay/src/metrics/function_syntax.dart';
import 'package:assay/src/rule_core/resolved_unit.dart';
import 'package:assay/src/rule_core/rule.dart';
import 'package:assay/src/rule_core/rule_parameters.dart';
import 'package:assay/src/rule_core/violation.dart';

/// The violations of [rule], a rule that limits a metric of a function, in
/// [unit]: one for each function whose value is over [limit], in source
/// order. A value equal to the limit is no violation, and with no limit
/// there is none at all.
///
/// [valueOf] measures a function. [messageFor] is what a violation says: it
/// names the measured value and the limit, `max`. A violation covers the
/// name of its function; a closure has none and is covered at its parameter
/// list.
List<Violation> functionsOverLimit({
  required Rule rule,
  required ResolvedUnit unit,
  required Limit limit,
  required int Function(FunctionSyntax function) valueOf,
  required String Function(int value, int max) messageFor,
}) {
  final max = limit.max;
  if (max == null) return const [];
  return [
    for (final function in functionsOf(unit.unit))
      if (valueOf(function) case final value when limit.isPassedBy(value))
        Violation(
          rule: rule.name,
          file: unit.path,
          range: _rangeOf(unit, function.nameRange),
          message: messageFor(value, max),
          howToFix: rule.howToFix,
        ),
  ];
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
