/// What the rules of control flow ask about local variables and jumps: which
/// locals a stretch of code mentions or writes, whether a closure captures
/// one, and whether a stretch of code can leave the way it was entered.
library;

import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/visitor.dart';
import 'package:analyzer/dart/element/element.dart';

/// The local variable or the parameter that [expression] is, without its
/// parentheses, or `null` where it is anything else.
Element? localNamedBy(Expression expression) =>
    switch (expression.unParenthesized) {
      SimpleIdentifier(:final element?) when isLocal(element) =>
        element.baseElement,
      _ => null,
    };

/// Whether [element] is a local variable or a parameter.
bool isLocal(Element element) =>
    element is LocalVariableElement || element is FormalParameterElement;

/// The local variables and parameters that [node] mentions, read or
/// written, closures in it included.
Set<Element> localsMentionedIn(AstNode node) {
  final mentioned = <Element>{};
  node.accept(_Mentions(mentioned));
  return mentioned;
}

/// Whether [node] mentions [variable], read or written.
bool mentions(AstNode node, Element variable) =>
    localsMentionedIn(node).contains(variable);

/// The local variables and parameters that [node] assigns, increments or
/// decrements, closures in it included.
Set<Element> localsWrittenIn(AstNode node) {
  final written = <Element>{};
  node.accept(_Writes(written));
  return written;
}

/// Whether a function literal or a local function inside [node] mentions
/// [variable]: a call of it may then read or write the variable unseen.
bool isCapturedIn(AstNode node, Element variable) {
  final closures = <AstNode>[];
  node.accept(_Closures(closures));
  return closures.any((closure) => mentions(closure, variable));
}

/// The function body that [node] is in, or `null` outside of one.
FunctionBody? enclosingBodyOf(AstNode node) =>
    node.thisOrAncestorOfType<FunctionBody>();

/// The body of the function around [node] that declares [variable], a
/// local variable or a parameter, or `null` where none of them does.
FunctionBody? declaringBodyOf(AstNode node, Element variable) {
  final offset = variable.firstFragment.nameOffset;
  if (offset == null) return null;
  for (AstNode? around = node; around != null; around = around.parent) {
    final body = switch (around) {
      FunctionExpression(:final body) ||
      MethodDeclaration(:final body) ||
      ConstructorDeclaration(:final body) => body,
      _ => null,
    };
    if (body != null && around.offset <= offset && offset < around.end) {
      return body;
    }
  }
  return null;
}

/// Whether [node] holds a jump that may leave it other than at its end: a
/// `break`, a `continue`, a `return`, a `throw` or a `rethrow`, outside of
/// the closures in it.
bool holdsJump(AstNode node) {
  final found = _JumpFinder();
  node.accept(found);
  return found.found;
}

/// Whether [node] holds a `continue` that starts the next pass of [loop],
/// with or without a label.
bool continuesLoop(AstNode node, Statement loop) {
  final found = _ContinueFinder(loop);
  node.accept(found);
  return found.found;
}

/// Collects the local variables and parameters that the names it visits
/// refer to.
final class _Mentions extends RecursiveAstVisitor<void> {
  _Mentions(this._mentioned);

  final Set<Element> _mentioned;

  @override
  void visitSimpleIdentifier(SimpleIdentifier node) {
    final element = node.element ?? node.writeOrReadElement;
    if (element != null && isLocal(element)) {
      _mentioned.add(element.baseElement);
    }
  }
}

extension on SimpleIdentifier {
  /// What an assigned name refers to, where the name itself is not
  /// resolved: the target of a compound assignment or of `++`.
  Element? get writeOrReadElement => switch (parent) {
    AssignmentExpression(:final writeElement) => writeElement,
    PostfixExpression(:final writeElement) => writeElement,
    PrefixExpression(:final writeElement) => writeElement,
    _ => null,
  };
}

/// Collects the local variables and parameters that the writes it visits
/// assign.
final class _Writes extends RecursiveAstVisitor<void> {
  _Writes(this._written);

  final Set<Element> _written;

  void _add(Element? element) {
    if (element != null && isLocal(element)) {
      _written.add(element.baseElement);
    }
  }

  @override
  void visitAssignmentExpression(AssignmentExpression node) {
    _add(node.writeElement);
    super.visitAssignmentExpression(node);
  }

  @override
  void visitPostfixExpression(PostfixExpression node) {
    _add(node.writeElement);
    super.visitPostfixExpression(node);
  }

  @override
  void visitPrefixExpression(PrefixExpression node) {
    _add(node.writeElement);
    super.visitPrefixExpression(node);
  }
}

/// Collects the function literals and the local functions it visits.
final class _Closures extends RecursiveAstVisitor<void> {
  _Closures(this._closures);

  final List<AstNode> _closures;

  @override
  void visitFunctionExpression(FunctionExpression node) {
    _closures.add(node);
  }
}

/// Finds a jump outside of closures.
final class _JumpFinder extends RecursiveAstVisitor<void> {
  bool found = false;

  @override
  void visitBreakStatement(BreakStatement node) => found = true;

  @override
  void visitContinueStatement(ContinueStatement node) => found = true;

  @override
  void visitReturnStatement(ReturnStatement node) => found = true;

  @override
  void visitThrowExpression(ThrowExpression node) => found = true;

  @override
  void visitRethrowExpression(RethrowExpression node) => found = true;

  @override
  void visitFunctionExpression(FunctionExpression node) {}
}

/// Finds a `continue` that starts the next pass of one loop.
final class _ContinueFinder extends RecursiveAstVisitor<void> {
  _ContinueFinder(this._loop);

  final Statement _loop;

  bool found = false;

  @override
  void visitContinueStatement(ContinueStatement node) {
    if (identical(node.target, _loop)) found = true;
  }

  @override
  void visitFunctionExpression(FunctionExpression node) {}
}
