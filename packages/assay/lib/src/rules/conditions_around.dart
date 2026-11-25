/// Which condition a node tests before a part of it runs.
library;

import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/token.dart';

/// The condition that [parent] tests before its part [child] runs: of an
/// `if` (its `when` clause too), a conditional, a `while`, and the left
/// operand of `&&` and `||`; `null` where [parent] is none of them or
/// [child] is the condition itself.
Expression? conditionOver(AstNode parent, AstNode child) {
  final condition = switch (parent) {
    IfStatement(:final caseClause?) =>
      caseClause.guardedPattern.whenClause?.expression,
    IfStatement(:final expression) => expression,
    IfElement(:final caseClause?) =>
      caseClause.guardedPattern.whenClause?.expression,
    IfElement(:final expression) => expression,
    ConditionalExpression(:final condition) => condition,
    WhileStatement(:final condition) => condition,
    BinaryExpression(:final leftOperand, :final operator)
        when _isLogical(operator) =>
      leftOperand,
    _ => null,
  };
  return condition == null || _isWithin(child, condition) ? null : condition;
}

bool _isLogical(Token operator) =>
    operator.type == TokenType.AMPERSAND_AMPERSAND ||
    operator.type == TokenType.BAR_BAR;

bool _isWithin(AstNode node, AstNode outer) =>
    node.offset >= outer.offset && node.end <= outer.end;
