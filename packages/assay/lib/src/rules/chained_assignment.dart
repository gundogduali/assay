import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/visitor.dart';
import 'package:assay/src/configuration/configuration.dart' show Preset;
import 'package:assay/src/rule_core/resolved_unit.dart';
import 'package:assay/src/rule_core/rule.dart';
import 'package:assay/src/rule_core/rule_parameters.dart';
import 'package:assay/src/rule_core/tier.dart';
import 'package:assay/src/rule_core/violation.dart';

/// Reports an assignment whose value is itself an assignment:
/// `first = second = 0`, `total += step = next()`. One expression then
/// writes two places, and which value reaches the first of them is the
/// value of the inner assignment, not what its target reads back after
/// it: a setter that changes what it stores, or a field that a getter
/// computes, gives the two places different values.
///
/// Brackets do not hide an inner assignment: `first = (second = 0)` is
/// reported as well. A chain of three or more is reported once, at the
/// outermost assignment.
///
/// A violation covers the whole chain. There is no fix: which target
/// reads the value from which is the author's to write out.
final class ChainedAssignment extends Rule {
  /// Creates the rule.
  const ChainedAssignment();

  @override
  String get name => 'chained_assignment';

  @override
  Tier get tier => Tier.advisory;

  @override
  RuleScope get scope => RuleScope.dart;

  @override
  Preset get lowestPreset => Preset.strict;

  @override
  String get message =>
      'This assignment writes the value of another assignment, so one '
      'expression changes two places.';

  @override
  String get howToFix => 'Give each target an assignment of its own.';

  @override
  List<Violation> violationsIn(ResolvedUnit unit, RuleParameters parameters) {
    final chains = <AssignmentExpression>[];
    unit.unit.accept(_Chains(chains));
    return [for (final chain in chains) violationAt(unit, chain)];
  }
}

/// Collects each outermost assignment whose value is an assignment.
final class _Chains extends RecursiveAstVisitor<void> {
  _Chains(this._chains);

  final List<AssignmentExpression> _chains;

  @override
  void visitAssignmentExpression(AssignmentExpression node) {
    if (node.rightHandSide.unParenthesized is AssignmentExpression &&
        !_isValueOfAssignment(node)) {
      _chains.add(node);
    }
    super.visitAssignmentExpression(node);
  }

  /// Whether [node] is, within brackets or not, the value of another
  /// assignment.
  static bool _isValueOfAssignment(AssignmentExpression node) {
    AstNode child = node;
    var parent = node.parent;
    while (parent is ParenthesizedExpression) {
      child = parent;
      parent = parent.parent;
    }
    return parent is AssignmentExpression && parent.rightHandSide == child;
  }
}
