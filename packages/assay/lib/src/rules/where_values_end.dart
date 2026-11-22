/// Where a value that a function creates ends: returned by the function, or
/// assigned on from the local variable it starts in.
library;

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
    VariableDeclaration() =>
      _endsOf(_localDeclaredBy(outer), method.body)?.isReturned ?? false,
    _ => false,
  };
}

/// The assignments that take the local variable which starts with [value]:
/// each assignment, in the function around [value], whose value is that
/// variable, also with a cascade on it. Empty when [value] is not what a
/// local variable starts with.
///
/// An assignment in a function declared inside that function runs when that
/// one is called, and is left out.
List<AssignmentExpression> assignmentsOfVariableStartingWith(Expression value) {
  final outer = value.parent;
  if (outer is! VariableDeclaration) return const [];
  final body = outer.thisOrAncestorOfType<FunctionBody>();
  if (body == null) return const [];
  return _endsOf(_localDeclaredBy(outer), body)?.assignments ?? const [];
}

/// Whether [statement] returns from [method], and from no function declared
/// inside it.
bool _isOf(ReturnStatement statement, MethodDeclaration method) =>
    statement.thisOrAncestorOfType<FunctionBody>() == method.body;

/// The local variable that [declaration] declares, or `null` when it
/// declares a field or a top-level variable.
LocalVariableElement? _localDeclaredBy(VariableDeclaration declaration) =>
    switch (declaration.declaredFragment?.element) {
      final LocalVariableElement local => local,
      _ => null,
    };

/// Where [variable] ends in [body], or `null` when there is no variable.
_EndsOfVariable? _endsOf(LocalVariableElement? variable, FunctionBody body) {
  if (variable == null) return null;
  final ends = _EndsOfVariable(variable);
  body.accept(ends);
  return ends;
}

/// Finds where one local variable ends in a body: whether a `return`
/// statement returns it, and which assignments take it, of the body's own
/// and of no function declared inside it.
final class _EndsOfVariable extends RecursiveAstVisitor<void> {
  _EndsOfVariable(this._variable);

  final LocalVariableElement _variable;

  /// Whether the body returns the variable.
  bool isReturned = false;

  /// The assignments whose value is the variable.
  final List<AssignmentExpression> assignments = [];

  @override
  void visitReturnStatement(ReturnStatement node) {
    if (_isTheVariable(node.expression)) isReturned = true;
    super.visitReturnStatement(node);
  }

  @override
  void visitAssignmentExpression(AssignmentExpression node) {
    if (_isTheVariable(node.rightHandSide)) assignments.add(node);
    super.visitAssignmentExpression(node);
  }

  @override
  void visitFunctionExpression(FunctionExpression node) {}

  /// Whether [expression] is the variable, also with a cascade on it.
  bool _isTheVariable(Expression? expression) {
    var read = expression?.unParenthesized;
    while (read is CascadeExpression) {
      read = read.target.unParenthesized;
    }
    return read is SimpleIdentifier && read.element == _variable;
  }
}
