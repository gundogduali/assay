/// What the rules of security ask about where code runs: whether a release
/// build of the app holds it at all.
library;

import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/token.dart';
import 'package:analyzer/dart/element/element.dart';
import 'package:assay/src/rules/flutter_types.dart';

/// Whether [node] is debug-only code: code that a release build does not
/// run, so that what it does never reaches a user of the app.
///
/// It is code inside an `assert`, and code that runs only where a test of
/// Flutter's build modes holds: `kDebugMode` or `!kReleaseMode` (a profile
/// build is no release build either), alone or as a part of an `&&`. Such a
/// test guards the branch it leads to of an `if` statement or element and
/// of a conditional expression, the right side of `&&` (and of `||` where
/// the left side holds in a release build, `kReleaseMode ||`), and the
/// statements of a block after an `if` statement that leaves the block in
/// a release build: `if (kReleaseMode) return;`. `kProfileMode` is no test
/// of debug-only code: a profile build runs on devices.
bool isInDebugOnlyCode(AstNode node) {
  var inner = node;
  for (var outer = node.parent; outer != null; outer = outer.parent) {
    if (outer is Assertion || _guardsAsDebugOnly(outer, inner)) return true;
    if (outer is FunctionBody && outer.parent is! FunctionExpression) break;
    inner = outer;
  }
  return false;
}

/// Whether [outer] runs [inner], one of its parts, only in a build that is
/// no release build.
bool _guardsAsDebugOnly(AstNode outer, AstNode inner) => switch (outer) {
  IfStatement(
    caseClause: null,
    :final expression,
    :final thenStatement,
    :final elseStatement,
  ) =>
    _branchIsDebugOnly(expression, inner, thenStatement, elseStatement),
  IfElement(
    caseClause: null,
    :final expression,
    :final thenElement,
    :final elseElement,
  ) =>
    _branchIsDebugOnly(expression, inner, thenElement, elseElement),
  ConditionalExpression(
    :final condition,
    :final thenExpression,
    :final elseExpression,
  ) =>
    _branchIsDebugOnly(condition, inner, thenExpression, elseExpression),
  BinaryExpression(:final operator, :final leftOperand, :final rightOperand)
      when inner == rightOperand =>
    switch (operator.type) {
      TokenType.AMPERSAND_AMPERSAND => _holdsOnlyInDebug(leftOperand),
      TokenType.BAR_BAR => _failsOnlyInDebug(leftOperand),
      _ => false,
    },
  Block(:final statements) => _followsReleaseExit(statements, inner),
  _ => false,
};

/// Whether [inner] is the branch of a test of [condition] that runs only
/// in a build that is no release build: [whenTrue] where [condition] holds
/// only there, [whenFalse] where it fails only there.
bool _branchIsDebugOnly(
  Expression condition,
  AstNode inner,
  AstNode whenTrue,
  AstNode? whenFalse,
) =>
    (inner == whenTrue && _holdsOnlyInDebug(condition)) ||
    (inner == whenFalse && _failsOnlyInDebug(condition));

/// Whether [inner], a statement of [statements], follows an `if` statement
/// that leaves the block in a release build: whose condition fails only
/// in a build that is no release build, and whose branch leaves.
bool _followsReleaseExit(List<Statement> statements, AstNode inner) {
  for (final statement in statements) {
    if (statement == inner) return false;
    if (statement is IfStatement &&
        statement.caseClause == null &&
        statement.elseStatement == null &&
        _failsOnlyInDebug(statement.expression) &&
        _leaves(statement.thenStatement)) {
      return true;
    }
  }
  return false;
}

/// Whether [statement] always leaves the block it is in: a `return`, a
/// `throw` or a block that ends with one.
bool _leaves(Statement statement) => switch (statement) {
  ReturnStatement() => true,
  ExpressionStatement(:final expression) => expression is ThrowExpression,
  Block(:final statements) => statements.isNotEmpty && _leaves(statements.last),
  _ => false,
};

/// Whether [condition] holds only in a build that is no release build:
/// `kDebugMode`, `!kReleaseMode`, the negation of a condition that fails
/// only there, or an `&&` with one of them on either side.
bool _holdsOnlyInDebug(Expression condition) =>
    switch (condition.unParenthesized) {
      PrefixExpression(:final operator, :final operand)
          when operator.type == TokenType.BANG =>
        _failsOnlyInDebug(operand),
      BinaryExpression(:final operator, :final leftOperand, :final rightOperand)
          when operator.type == TokenType.AMPERSAND_AMPERSAND =>
        _holdsOnlyInDebug(leftOperand) || _holdsOnlyInDebug(rightOperand),
      final Expression plain => _isBuildMode(plain, _debugMode),
    };

/// Whether [condition] fails only in a build that is no release build:
/// `kReleaseMode`, `!kDebugMode`, the negation of a condition that holds
/// only there, or an `||` with one of them on either side.
bool _failsOnlyInDebug(Expression condition) =>
    switch (condition.unParenthesized) {
      PrefixExpression(:final operator, :final operand)
          when operator.type == TokenType.BANG =>
        _holdsOnlyInDebug(operand),
      BinaryExpression(:final operator, :final leftOperand, :final rightOperand)
          when operator.type == TokenType.BAR_BAR =>
        _failsOnlyInDebug(leftOperand) || _failsOnlyInDebug(rightOperand),
      final Expression plain => _isBuildMode(plain, _releaseMode),
    };

/// Whether [expression] reads the constant of Flutter named [name].
bool _isBuildMode(Expression expression, String name) {
  final element = switch (expression) {
    SimpleIdentifier(:final element) => element,
    PrefixedIdentifier(:final element) => element,
    _ => null,
  };
  final constant = element is GetterElement ? element.variable : element;
  return constant is TopLevelVariableElement &&
      constant.name == name &&
      isDeclaredInFlutter(constant);
}

const _debugMode = 'kDebugMode';
const _releaseMode = 'kReleaseMode';
