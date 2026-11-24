/// The functions, methods and getters of a file as the rules on what a
/// function returns see them: their name, body and declared return type,
/// whether they override another member, and the returns of their body.
library;

import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/token.dart';
import 'package:analyzer/dart/ast/visitor.dart';
import 'package:analyzer/dart/element/element.dart';
import 'package:analyzer/dart/element/type.dart';

/// A function, a method or a getter declared with a body that runs code.
final class DeclaredFunction {
  const DeclaredFunction._(this.name, this.body, this.returnType, this.element);

  /// The name of the declaration.
  final Token name;

  /// The body: a block or an expression body.
  final FunctionBody body;

  /// The return type as written, or `null` where none is written.
  final DartType? returnType;

  /// The declared function, method or getter.
  final ExecutableElement element;

  /// Whether the declaration is a method or a getter of an instance that
  /// overrides a member of a superclass, a mixin or an interface.
  bool get isOverride {
    final member = element;
    if (member.isStatic) return false;
    final owner = member.enclosingElement;
    final name = Name.forElement(member);
    if (owner is! InterfaceElement || name == null) return false;
    return owner.getOverridden(name)?.isNotEmpty ?? false;
  }

  /// Whether a subclass can override the declaration: it is a member of
  /// an instance of a mixin, of a class that another library may extend,
  /// implement or mix in, or of a `final` class that a class of its own
  /// library extends or implements.
  bool get isOverridable {
    final member = element;
    if (member.isStatic) return false;
    return switch (member.enclosingElement) {
      final ClassElement owner => !owner.isFinal || _hasSubtypeInLibrary(owner),
      MixinElement() => true,
      _ => false,
    };
  }

  static bool _hasSubtypeInLibrary(ClassElement owner) =>
      owner.library.classes.any(
        (other) =>
            other != owner &&
            other.allSupertypes.any((type) => type.element == owner),
      );

  /// The returns of the body, outside of the closures and the local
  /// functions in it.
  List<ReturnStatement> get returns {
    final found = <ReturnStatement>[];
    body.accept(_Returns(found));
    return found;
  }

  /// Whether a comment in the body holds one of [markers] as a word.
  bool holdsMarkerComment(List<String> markers) {
    final marker = RegExp('\\b(${markers.map(RegExp.escape).join('|')})\\b');
    for (
      Token? token = body.beginToken;
      token != null && token.offset <= body.end;
      token = token.next
    ) {
      for (
        Token? comment = token.precedingComments;
        comment != null;
        comment = comment.next
      ) {
        if (marker.hasMatch(comment.lexeme)) return true;
      }
      if (token == body.endToken) break;
    }
    return false;
  }
}

/// The functions, methods and getters of [unit] that have a body which
/// runs code, generators left out.
List<DeclaredFunction> declaredFunctionsOf(CompilationUnit unit) {
  final found = <DeclaredFunction>[];
  unit.accept(_Declarations(found));
  return found;
}

/// Collects the declarations with a body that runs code.
final class _Declarations extends RecursiveAstVisitor<void> {
  _Declarations(this._found);

  final List<DeclaredFunction> _found;

  @override
  void visitFunctionDeclaration(FunctionDeclaration node) {
    _add(
      node.name,
      node.functionExpression.body,
      node.returnType,
      node.declaredFragment?.element,
    );
    super.visitFunctionDeclaration(node);
  }

  @override
  void visitMethodDeclaration(MethodDeclaration node) {
    if (!node.isSetter && !node.isOperator) {
      _add(
        node.name,
        node.body,
        node.returnType,
        node.declaredFragment?.element,
      );
    }
    super.visitMethodDeclaration(node);
  }

  void _add(
    Token name,
    FunctionBody body,
    TypeAnnotation? returnType,
    ExecutableElement? element,
  ) {
    final runsCode =
        body is BlockFunctionBody || body is ExpressionFunctionBody;
    if (element == null || !runsCode || body.isGenerator) return;
    _found.add(DeclaredFunction._(name, body, returnType?.type, element));
  }
}

/// Collects the returns of a body outside of the closures in it.
final class _Returns extends RecursiveAstVisitor<void> {
  _Returns(this._found);

  final List<ReturnStatement> _found;

  @override
  void visitReturnStatement(ReturnStatement node) {
    _found.add(node);
    super.visitReturnStatement(node);
  }

  @override
  void visitFunctionExpression(FunctionExpression node) {}
}

/// The executable elements that [unit] names other than to call them: a
/// function or a method torn off, given as a value.
Set<Element> tornOffIn(CompilationUnit unit) {
  final found = <Element>{};
  unit.accept(_TearOffs(found));
  return found;
}

/// Collects the functions and methods named other than in a call.
final class _TearOffs extends RecursiveAstVisitor<void> {
  _TearOffs(this._found);

  final Set<Element> _found;

  @override
  void visitSimpleIdentifier(SimpleIdentifier node) {
    final parent = node.parent;
    final isCalled = parent is MethodInvocation && parent.methodName == node;
    switch (node.element) {
      case final Element element
          when !isCalled &&
              (element is TopLevelFunctionElement ||
                  element is LocalFunctionElement ||
                  element is MethodElement):
        _found.add(element.baseElement);
    }
  }
}
