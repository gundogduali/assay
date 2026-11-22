import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/visitor.dart';
import 'package:analyzer/dart/element/element.dart';

/// Whether [value] is what [method] returns: the expression of its body, the
/// value of a `return` statement of it, or the value a local variable starts
/// with that a `return` statement of it then returns.
///
/// A function declared inside the method returns for itself, not for the
/// method.
bool isReturnedBy(Expression value, MethodDeclaration method) {
  final outer = value.parent;
  return switch (outer) {
    ExpressionFunctionBody() => outer == method.body,
    ReturnStatement() => _isOf(outer, method),
    VariableDeclaration(:final declaredFragment?) => _returns(
      method,
      declaredFragment.element,
    ),
    _ => false,
  };
}

/// Whether [statement] returns from [method], and from no function declared
/// inside it.
bool _isOf(ReturnStatement statement, MethodDeclaration method) =>
    statement.thisOrAncestorOfType<FunctionBody>() == method.body;

/// Whether a `return` statement of [method] returns [variable], also with a
/// cascade on it.
bool _returns(MethodDeclaration method, Element variable) {
  if (variable is! LocalVariableElement) return false;
  final finder = _ReturnOfVariableFinder(variable);
  method.body.accept(finder);
  return finder.found;
}

/// Finds out whether a body returns one local variable: in a `return`
/// statement of its own, and of no function declared inside it.
final class _ReturnOfVariableFinder extends RecursiveAstVisitor<void> {
  _ReturnOfVariableFinder(this._variable);

  final LocalVariableElement _variable;

  /// Whether the body returns the variable.
  bool found = false;

  @override
  void visitReturnStatement(ReturnStatement node) {
    var returned = node.expression?.unParenthesized;
    while (returned is CascadeExpression) {
      returned = returned.target.unParenthesized;
    }
    if (returned is SimpleIdentifier && returned.element == _variable) {
      found = true;
    }
  }

  @override
  void visitFunctionExpression(FunctionExpression node) {}
}
