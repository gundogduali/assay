/// What the rules of security follow of a variable: the value it is given
/// where it is declared, where nothing can give it another one.
library;

import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/visitor.dart';
import 'package:analyzer/dart/element/element.dart';
import 'package:assay/src/rules/local_flow.dart';

/// The variable that [expression] reads by its name, its prefixed name or
/// a property access: a local variable, a parameter, a field or a variable
/// at the top level, but not a getter written as one.
VariableElement? variableReadBy(Expression expression) {
  final element = switch (expression.unParenthesized) {
    SimpleIdentifier(:final element) => element,
    PrefixedIdentifier(:final element) => element,
    PropertyAccess(:final propertyName) => propertyName.element,
    _ => null,
  };
  return switch (element?.baseElement) {
    GetterElement(:final variable, isOriginVariable: true) => variable,
    final VariableElement variable => variable,
    _ => null,
  };
}

/// The expression that gives [expression], a read of a variable, its value
/// where nothing can give the variable another one, or `null` where it may
/// have another value or its declaration is not seen.
///
/// That is the initializer of a constant, wherever it is declared; of a
/// local variable that is final or that nothing in its function writes
/// again; and, where [finalOfFile] says so, of a final field or a final
/// variable at the top level declared in [unit]. A parameter is never
/// followed: its value comes from the caller.
Expression? initialValueOf(
  Expression expression,
  CompilationUnit unit, {
  bool finalOfFile = false,
}) {
  final variable = variableReadBy(expression);
  if (variable == null || variable is FormalParameterElement) return null;
  // The initializer of a constant is what both hosts evaluate it from,
  // wherever it is declared; its value is not asked for, so that a
  // constant chosen by a condition is never taken for one of its sides.
  if (variable.isConst) return variable.constantInitializer;
  if (variable is LocalVariableElement) {
    return _initializerOfLocal(variable, expression);
  }
  if (finalOfFile && variable.isFinal) {
    return _membersOf(unit)[variable.baseElement]?.initializer;
  }
  return null;
}

/// The declarations of the fields and the variables at the top level of
/// each unit, by their element: gathered once for a unit, so that a rule
/// that follows many reads in a file does not walk the file for each.
final _members = Expando<Map<Element, VariableDeclaration>>();

/// The declarations of the fields and the variables at the top level of
/// [unit], by their element.
Map<Element, VariableDeclaration> _membersOf(CompilationUnit unit) =>
    _members[unit] ??= (_Members()..visitCompilationUnit(unit)).found;

/// Gathers the declarations of fields and of variables at the top level,
/// and walks into no body of a function and no initializer, where none is
/// declared.
final class _Members extends RecursiveAstVisitor<void> {
  final Map<Element, VariableDeclaration> found = {};

  @override
  void visitVariableDeclaration(VariableDeclaration node) {
    if (node.declaredFragment?.element.baseElement case final element?) {
      found[element] = node;
    }
  }

  @override
  void visitBlockFunctionBody(BlockFunctionBody node) {}

  @override
  void visitExpressionFunctionBody(ExpressionFunctionBody node) {}
}

/// The initializer of [variable], a local variable that [read] reads,
/// where it is final or nothing in its function writes it again.
Expression? _initializerOfLocal(LocalVariableElement variable, AstNode read) {
  final body = outermostBodyOf(read);
  if (body == null) return null;
  final declaration = _declarationIn(body, variable);
  if (declaration == null) return null;
  if (!variable.isFinal && localsWrittenIn(body).contains(variable)) {
    return null;
  }
  return declaration.initializer;
}

/// The body of the function that holds [node] and is held by no other
/// function: of a declaration, a method or a constructor; `null` outside
/// of one.
FunctionBody? outermostBodyOf(AstNode node) {
  FunctionBody? outermost;
  for (AstNode? place = node; place != null; place = place.parent) {
    if (place is FunctionBody) outermost = place;
    if (place is ClassMember || place is CompilationUnitMember) break;
  }
  return outermost;
}

/// The declaration of [variable] inside [node], or `null` where it has
/// none there.
VariableDeclaration? _declarationIn(AstNode node, VariableElement variable) {
  final found = _Declaration(variable.baseElement);
  node.accept(found);
  return found.declaration;
}

/// Finds the declaration of one variable.
final class _Declaration extends RecursiveAstVisitor<void> {
  _Declaration(this._variable);

  final Element _variable;

  VariableDeclaration? declaration;

  @override
  void visitVariableDeclaration(VariableDeclaration node) {
    if (node.declaredFragment?.element.baseElement == _variable) {
      declaration = node;
      return;
    }
    super.visitVariableDeclaration(node);
  }
}
