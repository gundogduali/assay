/// Which conditions a function knows to be true or false where a node of it
/// runs, for the rules that leave alone a call or a cast that a test before
/// it makes safe.
library;

import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/token.dart';
import 'package:assay/src/rules/statement_unwrapping.dart';

/// Whether a condition of [condition]'s kind that the code knows to be
/// true, where [isTrue] is `true`, or false, where it is `false`, makes
/// what a rule asks for safe.
typedef KnownCondition =
    bool Function(Expression condition, {required bool isTrue});

/// Whether a condition known where [node] runs matches [matches].
///
/// A condition is known true in the then-part of an `if`, of a collection
/// `if` or of a conditional, on the right of `&&`, and in the body of a
/// `while` loop. It is known false in the else-part, on the right of `||`,
/// and after an `if` without an else-part whose then-part always leaves,
/// earlier in a block. A condition known true that is a `&&` makes both of
/// its operands known true, one known false that is a `||` makes both
/// known false, and a `!` turns the one into the other.
///
/// An `if` with a pattern is not asked. Nothing outside the function that
/// holds [node] is asked, since the function may run when the test is long
/// past, and nothing that may change the tested value between the test
/// and [node] is looked for: the test is taken at its word.
bool isKnownAt(AstNode node, KnownCondition matches) {
  var child = node;
  for (
    var parent = node.parent;
    parent != null && parent is! FunctionBody;
    child = parent, parent = parent.parent
  ) {
    for (final (condition, isTrue) in _knownAt(parent, child)) {
      if (_holds(condition, matches, isTrue: isTrue)) return true;
    }
  }
  return false;
}

/// The conditions that [parent] knows, each true or false, where its part
/// [child] runs.
Iterable<(Expression, bool)> _knownAt(AstNode parent, AstNode child) sync* {
  final parts = _branchesOf(parent);
  if (parts != null) {
    final (condition, thenPart, elsePart) = parts;
    if (identical(child, thenPart)) yield (condition, true);
    if (identical(child, elsePart)) yield (condition, false);
    return;
  }
  switch (parent) {
    case BinaryExpression(:final leftOperand, :final operator)
        when identical(child, parent.rightOperand):
      if (operator.type == TokenType.AMPERSAND_AMPERSAND) {
        yield (leftOperand, true);
      } else if (operator.type == TokenType.BAR_BAR) {
        yield (leftOperand, false);
      }
    case WhileStatement(:final condition, :final body)
        when identical(child, body):
      yield (condition, true);
    case Block(:final statements):
      yield* _earlierExits(statements, child);
  }
}

/// The condition, the then-part and the else-part of [node], where it is
/// an `if` without a pattern, a collection `if` without one or a
/// conditional; `null` for any other node.
(Expression, AstNode, AstNode?)? _branchesOf(AstNode node) => switch (node) {
  IfStatement(caseClause: null, :final expression) => (
    expression,
    node.thenStatement,
    node.elseStatement,
  ),
  IfElement(caseClause: null, :final expression) => (
    expression,
    node.thenElement,
    node.elseElement,
  ),
  ConditionalExpression(:final condition) => (
    condition,
    node.thenExpression,
    node.elseExpression,
  ),
  _ => null,
};

/// The conditions known false after the statements before [child] in
/// [statements]: each of an `if` without an else-part whose then-part
/// always leaves.
Iterable<(Expression, bool)> _earlierExits(
  List<Statement> statements,
  AstNode child,
) sync* {
  for (final statement in statements) {
    if (identical(statement, child)) return;
    if (statement is IfStatement &&
        statement.caseClause == null &&
        statement.elseStatement == null &&
        alwaysLeaves(statement.thenStatement)) {
      yield (statement.expression, false);
    }
  }
}

/// Whether [condition], known true or false as [isTrue] says, or one of
/// its parts that this makes known, matches [matches].
bool _holds(
  Expression condition,
  KnownCondition matches, {
  required bool isTrue,
}) {
  final inner = condition.unParenthesized;
  if (matches(inner, isTrue: isTrue)) return true;
  return switch (inner) {
    PrefixExpression(:final operator, :final operand)
        when operator.type == TokenType.BANG =>
      _holds(operand, matches, isTrue: !isTrue),
    BinaryExpression(:final operator, :final leftOperand, :final rightOperand)
        when _splits(operator, isTrue: isTrue) =>
      _holds(leftOperand, matches, isTrue: isTrue) ||
          _holds(rightOperand, matches, isTrue: isTrue),
    _ => false,
  };
}

/// Whether a condition of [operator], known true or false as [isTrue]
/// says, makes both of its operands known the same: a true `&&` or a false
/// `||`.
bool _splits(Token operator, {required bool isTrue}) =>
    operator.type ==
    (isTrue ? TokenType.AMPERSAND_AMPERSAND : TokenType.BAR_BAR);
