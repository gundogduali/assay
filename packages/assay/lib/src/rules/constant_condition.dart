import 'package:analysis_server_plugin/edit/change_builder/change_builder.dart';
import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/token.dart';
import 'package:analyzer/dart/ast/visitor.dart';
import 'package:analyzer/source/source_range.dart';
import 'package:assay/src/rule_core/resolved_unit.dart';
import 'package:assay/src/rule_core/rule.dart';
import 'package:assay/src/rule_core/rule_fix.dart';
import 'package:assay/src/rule_core/rule_parameters.dart';
import 'package:assay/src/rule_core/tier.dart';
import 'package:assay/src/rule_core/violation.dart';

/// Reports each literal that fixes a condition or a part of it: a `true` or
/// `false` beside a value in `&&` or `||`, and a `switch` on a literal.
///
/// Beside a value, a boolean literal either decides the whole operation,
/// `ready && false` is always false and `ready || true` always true, or does
/// nothing, `true && ready` and `ready || false` are `ready`. Either way the
/// condition does not say what it tests: a value was left in from a test
/// run, or was meant to be another one. A `switch` on a literal takes the
/// same case every time.
///
/// It does not report:
///
/// - `false && value` and `true || value`, whose right operand never runs:
///   the analyzer reports it as dead code;
/// - an operation whose every operand is a literal, `true && false`, which
///   `literal_only_boolean_expressions` reports;
/// - a constant that is not a literal, `kDebugMode && verbose`: its value
///   is set elsewhere and is what the condition is meant to depend on;
/// - a `switch` on a record or a collection, `switch ((a, b))`, which is
///   how two values are matched at once.
///
/// A violation covers the literal, or the subject of the `switch`. The fix
/// deletes a literal that does nothing, with its operator, and is not
/// available where the literal decides the operation, since what was meant
/// cannot be told from the code.
final class ConstantCondition extends Rule {
  /// Creates the rule.
  const ConstantCondition();

  @override
  String get name => 'constant_condition';

  @override
  Tier get tier => Tier.advisory;

  @override
  RuleScope get scope => RuleScope.dart;

  @override
  String get message =>
      'This literal fixes the condition: it decides the operation whatever '
      'the other side is, or it does nothing.';

  @override
  String get howToFix =>
      'Delete a literal that does nothing; where it decides, write the '
      'condition that was meant or remove the dead part.';

  @override
  RuleFix get fix => const RuleFix(
    description: 'Delete the literal that does nothing',
    write: _deleteNeutralLiteral,
    isAvailableAt: _isNeutralLiteralAt,
  );

  @override
  List<Violation> violationsIn(ResolvedUnit unit, RuleParameters parameters) {
    final literals = <Expression>[];
    unit.unit.accept(_ConstantConditionCollector(literals));
    return [for (final literal in literals) violationAt(unit, literal)];
  }
}

/// Collects each literal that fixes a condition.
final class _ConstantConditionCollector extends RecursiveAstVisitor<void> {
  _ConstantConditionCollector(this._literals);

  final List<Expression> _literals;

  @override
  void visitBinaryExpression(BinaryExpression node) {
    final literal = _fixingLiteralOf(node);
    if (literal != null) _literals.add(literal);
    super.visitBinaryExpression(node);
  }

  @override
  void visitSwitchStatement(SwitchStatement node) {
    _judgeSubject(node.expression);
    super.visitSwitchStatement(node);
  }

  @override
  void visitSwitchExpression(SwitchExpression node) {
    _judgeSubject(node.expression);
    super.visitSwitchExpression(node);
  }

  void _judgeSubject(Expression subject) {
    final literal = subject.unParenthesized;
    if (literal is BooleanLiteral ||
        literal is IntegerLiteral ||
        literal is DoubleLiteral ||
        literal is SimpleStringLiteral ||
        literal is NullLiteral) {
      _literals.add(subject);
    }
  }
}

/// The boolean literal that fixes the `&&` or `||` [node] beside an operand
/// that is not a literal, or `null` where there is none or where the
/// analyzer reports the right operand as dead code.
BooleanLiteral? _fixingLiteralOf(BinaryExpression node) {
  final operator = node.operator.type;
  if (operator != TokenType.AMPERSAND_AMPERSAND &&
      operator != TokenType.BAR_BAR) {
    return null;
  }
  final left = node.leftOperand.unParenthesized;
  final right = node.rightOperand.unParenthesized;
  if (left is BooleanLiteral && !_isLiteralOnly(right)) {
    final killsRight = left.value == (operator == TokenType.BAR_BAR);
    return killsRight ? null : left;
  }
  if (right is BooleanLiteral && !_isLiteralOnly(left)) return right;
  return null;
}

/// Whether [expression] is made of literals and operators alone.
bool _isLiteralOnly(Expression expression) =>
    switch (expression.unParenthesized) {
      Literal() => true,
      BinaryExpression(:final leftOperand, :final rightOperand) =>
        _isLiteralOnly(leftOperand) && _isLiteralOnly(rightOperand),
      PrefixExpression(:final operand) => _isLiteralOnly(operand),
      _ => false,
    };

/// The literal of the violation at [site] and the operation it stands in,
/// where the literal does nothing there: `true` in `&&`, `false` in `||`.
(BooleanLiteral, BinaryExpression)? _neutralLiteralAt(FixSite site) {
  final literal = site.unit.unit
      .nodeCovering(offset: site.offset, length: site.length)
      ?.thisOrAncestorOfType<BooleanLiteral>();
  final operation = _operationOf(literal);
  if (literal == null || operation == null) return null;
  final isNeutral =
      literal.value ==
      (operation.operator.type == TokenType.AMPERSAND_AMPERSAND);
  return isNeutral ? (literal, operation) : null;
}

/// The operation [literal] is an operand of, through any parentheses, or
/// `null` where it is none.
BinaryExpression? _operationOf(BooleanLiteral? literal) {
  var node = literal?.parent;
  while (node is ParenthesizedExpression) {
    node = node.parent;
  }
  return node is BinaryExpression ? node : null;
}

bool _isNeutralLiteralAt(FixSite site) => _neutralLiteralAt(site) != null;

void _deleteNeutralLiteral(FixSite site, DartFileEditBuilder builder) {
  if (_neutralLiteralAt(site) case (_, final operation)?) {
    final left = operation.leftOperand;
    final kept = left.unParenthesized is BooleanLiteral
        ? operation.rightOperand
        : left;
    builder.addSimpleReplacement(
      SourceRange(operation.offset, operation.length),
      site.unit.content.substring(kept.offset, kept.end),
    );
  }
}
