import 'package:analysis_server_plugin/edit/change_builder/change_builder.dart';
import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/visitor.dart';
import 'package:analyzer/source/source_range.dart';
import 'package:assay/src/rule_core/resolved_unit.dart';
import 'package:assay/src/rule_core/rule.dart';
import 'package:assay/src/rule_core/rule_fix.dart';
import 'package:assay/src/rule_core/rule_parameters.dart';
import 'package:assay/src/rule_core/tier.dart';
import 'package:assay/src/rule_core/violation.dart';
import 'package:assay/src/rules/same_code.dart';

/// Reports each operand of a logical pattern that repeats an earlier operand
/// of the same chain: `case 1 || 2 || 1`, `case int() && int()`.
///
/// A chain is a run of `||` patterns, or of `&&` patterns, written one after
/// the other; a pattern in parentheses is one operand of the chain it stands
/// in and is not taken apart. Two operands are the same when they are the
/// same code, as `no_equal_branches` compares branches. An operand that
/// declares a variable is never compared, since the two sides of `||` must
/// declare the same variables anyway.
///
/// A repeated operand of `||` can never match where the earlier one did
/// not, and a repeated operand of `&&` tests what was tested: either was
/// most often meant to be another value, which is then missing.
///
/// A violation covers the operand that repeats. Its fix deletes that
/// operand with the operator before it.
final class DuplicatePatternAlternative extends Rule {
  /// Creates the rule.
  const DuplicatePatternAlternative();

  @override
  String get name => 'duplicate_pattern_alternative';

  @override
  Tier get tier => Tier.advisory;

  @override
  RuleScope get scope => RuleScope.dart;

  @override
  String get message =>
      'This operand repeats an earlier operand of the same logical pattern, '
      'so it tests nothing new.';

  @override
  String get howToFix =>
      'Write the value that was meant, or delete the repeated operand.';

  @override
  RuleFix get fix => const RuleFix(
    description: 'Delete the repeated operand',
    write: _deleteOperand,
  );

  @override
  List<Violation> violationsIn(ResolvedUnit unit, RuleParameters parameters) {
    final operands = <DartPattern>[];
    unit.unit.accept(_RepeatedOperandCollector(operands));
    return [for (final operand in operands) violationAt(unit, operand)];
  }
}

/// Collects each operand of a logical pattern that repeats an earlier one.
final class _RepeatedOperandCollector extends RecursiveAstVisitor<void> {
  _RepeatedOperandCollector(this._operands);

  final List<DartPattern> _operands;

  @override
  void visitLogicalOrPattern(LogicalOrPattern node) {
    if (node.parent is! LogicalOrPattern) _judge(_operandsOf(node));
    super.visitLogicalOrPattern(node);
  }

  @override
  void visitLogicalAndPattern(LogicalAndPattern node) {
    if (node.parent is! LogicalAndPattern) _judge(_operandsOf(node));
    super.visitLogicalAndPattern(node);
  }

  void _judge(List<DartPattern> operands) {
    for (var later = 1; later < operands.length; later++) {
      final operand = operands[later];
      if (patternDeclaresVariable(operand)) continue;
      if (operands.take(later).any((earlier) => sameCode(earlier, operand))) {
        _operands.add(operand);
      }
    }
  }

  /// The operands of the chain whose first link is [chain], in source
  /// order.
  static List<DartPattern> _operandsOf(DartPattern chain) {
    final operands = <DartPattern>[];
    _addOperands(chain, isOr: chain is LogicalOrPattern, to: operands);
    return operands;
  }

  /// Adds the operands of [pattern] to [to]: those of both its sides when
  /// it is a link of the chain, `||` where [isOr] holds and `&&` where it
  /// does not, and [pattern] itself where it is not.
  static void _addOperands(
    DartPattern pattern, {
    required bool isOr,
    required List<DartPattern> to,
  }) {
    switch (pattern) {
      case LogicalOrPattern(:final leftOperand, :final rightOperand) when isOr:
      case LogicalAndPattern(:final leftOperand, :final rightOperand)
          when !isOr:
        _addOperands(leftOperand, isOr: isOr, to: to);
        _addOperands(rightOperand, isOr: isOr, to: to);
      default:
        to.add(pattern);
    }
  }
}

void _deleteOperand(FixSite site, DartFileEditBuilder builder) {
  final operand = _operandAt(site);
  final before = operand?.beginToken.previous?.previous;
  if (operand == null || before == null) return;
  builder.addDeletion(SourceRange(before.end, operand.end - before.end));
}

/// The repeated operand of the violation at [site]: the node it covers, or
/// the pattern that holds that node and is an operand of a logical
/// pattern, as a constant pattern holds its literal.
DartPattern? _operandAt(FixSite site) {
  var node = site.unit.unit.nodeCovering(
    offset: site.offset,
    length: site.length,
  );
  while (node != null && node.offset == site.offset && node.end == site.end) {
    final parent = node.parent;
    if (node is DartPattern &&
        (parent is LogicalOrPattern || parent is LogicalAndPattern)) {
      return node;
    }
    node = parent;
  }
  return null;
}
