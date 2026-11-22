import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/visitor.dart';
import 'package:assay/src/metrics/function_syntax.dart';

/// The nesting depth of [function]: the largest number of control-flow
/// statements of its body that stand one inside the other.
///
/// A control-flow statement is an `if`, a `for`, a `while`, a `do`, a
/// `switch` and a `try`, with or without braces. What stands directly in
/// the body is at depth 0. An `else if` is at the depth of the `if` it
/// continues, the cases of a switch are all one level inside it, and the
/// catch clauses and the `finally` of a `try` are at the depth of its body.
/// A block that belongs to no such statement adds no level, and neither
/// does an expression or an element of a collection literal.
///
/// A function declared inside [function] adds no level, and the statements
/// in it are that function's own: they are not counted here.
int nestingDepthOf(FunctionSyntax function) {
  final visitor = _DepthVisitor();
  function.body.accept(visitor);
  return visitor.deepest;
}

final class _DepthVisitor extends RecursiveAstVisitor<void> {
  int deepest = 0;

  int _depth = 0;

  @override
  void visitFunctionExpression(FunctionExpression node) {
    // A nested function has its own nesting depth.
  }

  @override
  void visitIfStatement(IfStatement node) {
    final otherwise = node.elseStatement;
    _oneLevelIn(() {
      node.thenStatement.accept(this);
      if (otherwise is! IfStatement) otherwise?.accept(this);
    });
    // An `else if` continues the chain at the depth of this statement.
    if (otherwise is IfStatement) otherwise.accept(this);
  }

  @override
  void visitForStatement(ForStatement node) =>
      _oneLevelIn(() => super.visitForStatement(node));

  @override
  void visitWhileStatement(WhileStatement node) =>
      _oneLevelIn(() => super.visitWhileStatement(node));

  @override
  void visitDoStatement(DoStatement node) =>
      _oneLevelIn(() => super.visitDoStatement(node));

  @override
  void visitSwitchStatement(SwitchStatement node) =>
      _oneLevelIn(() => super.visitSwitchStatement(node));

  @override
  void visitTryStatement(TryStatement node) =>
      _oneLevelIn(() => super.visitTryStatement(node));

  void _oneLevelIn(void Function() visit) {
    _depth++;
    if (_depth > deepest) deepest = _depth;
    visit();
    _depth--;
  }
}
