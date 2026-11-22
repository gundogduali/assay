import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/visitor.dart';

/// Whether [node] stands under a condition in its method: inside an `if`,
/// a conditional expression or a `switch`, or after an `if` statement that
/// can leave its function.
bool isUnderCondition(AstNode node) {
  var inner = node;
  for (
    var outer = node.parent;
    outer != null && outer is! MethodDeclaration;
    inner = outer, outer = outer.parent
  ) {
    final isBranch = switch (outer) {
      IfStatement(:final expression) ||
      IfElement(:final expression) => expression != inner,
      ConditionalExpression(:final condition) => condition != inner,
      SwitchStatement() => inner is SwitchMember,
      SwitchExpression() => inner is SwitchExpressionCase,
      _ => false,
    };
    if (isBranch) return true;
    if (outer is Block && _followsALeavingIf(outer, inner)) return true;
  }
  return false;
}

/// Whether [inner], a statement of [block], stands after an `if`
/// statement of the block that can leave its function.
bool _followsALeavingIf(Block block, AstNode inner) => block.statements
    .takeWhile((statement) => statement != inner)
    .any((statement) => statement is IfStatement && _canLeave(statement));

/// Whether [statement] holds a `return` or a `throw` of its function.
bool _canLeave(IfStatement statement) {
  final finder = _LeaveFinder();
  statement.accept(finder);
  return finder.found;
}

/// Finds out whether a part of a function holds a `return` or a `throw` of
/// that function: one that is in no function declared inside the part.
final class _LeaveFinder extends RecursiveAstVisitor<void> {
  /// Whether the part holds one.
  bool found = false;

  @override
  void visitReturnStatement(ReturnStatement node) {
    found = true;
  }

  @override
  void visitThrowExpression(ThrowExpression node) {
    found = true;
  }

  @override
  void visitFunctionExpression(FunctionExpression node) {}
}
