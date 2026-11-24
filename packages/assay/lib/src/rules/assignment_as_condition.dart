import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/token.dart';
import 'package:analyzer/dart/ast/visitor.dart';
import 'package:assay/src/configuration/configuration.dart';
import 'package:assay/src/rule_core/resolved_unit.dart';
import 'package:assay/src/rule_core/rule.dart';
import 'package:assay/src/rule_core/rule_parameters.dart';
import 'package:assay/src/rule_core/tier.dart';
import 'package:assay/src/rule_core/violation.dart';

/// Reports each condition that is an assignment of a `bool` with `=`, where
/// a comparison with `==` was most likely meant: `if (done = true)`.
///
/// The condition is that of an `if` and of a `for`, as a statement or as an
/// element of a collection, of a `while` or a `do` loop, of a conditional
/// expression and of an `assert`. It is reported when it is the assignment
/// as a whole, in any number of parentheses: the assignment sets the
/// variable and the branch is taken on the value assigned, so the test
/// decides nothing about what the variable held.
///
/// An assignment inside a condition that compares its result is left
/// alone, as in `while ((line = reader.readLine()) != null)`: there the
/// assignment is meant. So is a compound assignment such as `??=`, and an
/// assignment of a value that is not a `bool`, which cannot stand as a
/// condition anyway.
///
/// A violation covers the assignment.
final class AssignmentAsCondition extends Rule {
  /// Creates the rule.
  const AssignmentAsCondition();

  @override
  String get name => 'assignment_as_condition';

  @override
  Tier get tier => Tier.blocking;

  @override
  RuleScope get scope => RuleScope.dart;

  @override
  Preset get lowestPreset => Preset.recommended;

  @override
  String get message =>
      "This condition assigns with '=' instead of comparing, so it holds "
      'whenever the assigned value is true.';

  @override
  String get howToFix =>
      "Compare with '==', or assign on a line of its own before the "
      'condition.';

  @override
  List<Violation> violationsIn(ResolvedUnit unit, RuleParameters parameters) {
    final assignments = <AssignmentExpression>[];
    unit.unit.accept(_AssigningConditionCollector(assignments));
    return [
      for (final assignment in assignments) violationAt(unit, assignment),
    ];
  }
}

/// Collects each condition that is a plain assignment of a `bool`.
final class _AssigningConditionCollector extends RecursiveAstVisitor<void> {
  _AssigningConditionCollector(this._assignments);

  final List<AssignmentExpression> _assignments;

  @override
  void visitIfStatement(IfStatement node) {
    if (node.caseClause == null) _judge(node.expression);
    super.visitIfStatement(node);
  }

  @override
  void visitIfElement(IfElement node) {
    if (node.caseClause == null) _judge(node.expression);
    super.visitIfElement(node);
  }

  @override
  void visitWhileStatement(WhileStatement node) {
    _judge(node.condition);
    super.visitWhileStatement(node);
  }

  @override
  void visitDoStatement(DoStatement node) {
    _judge(node.condition);
    super.visitDoStatement(node);
  }

  @override
  void visitForStatement(ForStatement node) {
    if (node.forLoopParts case ForParts(:final condition?)) _judge(condition);
    super.visitForStatement(node);
  }

  @override
  void visitForElement(ForElement node) {
    if (node.forLoopParts case ForParts(:final condition?)) _judge(condition);
    super.visitForElement(node);
  }

  @override
  void visitConditionalExpression(ConditionalExpression node) {
    _judge(node.condition);
    super.visitConditionalExpression(node);
  }

  @override
  void visitAssertStatement(AssertStatement node) {
    _judge(node.condition);
    super.visitAssertStatement(node);
  }

  void _judge(Expression condition) {
    final expression = condition.unParenthesized;
    if (expression is AssignmentExpression &&
        expression.operator.type == TokenType.EQ &&
        (expression.staticType?.isDartCoreBool ?? false)) {
      _assignments.add(expression);
    }
  }
}
