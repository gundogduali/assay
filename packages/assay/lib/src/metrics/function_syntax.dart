import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/syntactic_entity.dart';
import 'package:analyzer/dart/ast/visitor.dart';
import 'package:analyzer/source/source_range.dart';
import 'package:meta/meta.dart';

/// The syntax of one function: what the metrics of a function are computed
/// from.
///
/// A function is a top-level function, a method, a getter, a setter, an
/// operator, a constructor that has a body, a local function or a closure.
/// A declaration with no body, such as an abstract method, is a function as
/// well; a constructor with no body is not. A function declared inside
/// another one is a function of its own.
@immutable
final class FunctionSyntax {
  const FunctionSyntax._({
    required this.nameRange,
    required this.parameters,
    required this.body,
    this.initializers = const [],
  });

  /// Where the function is named: its name, for a constructor the name of
  /// its class with the constructor's own name if it has one, and for a
  /// closure, which has no name, its parameter list.
  final SourceRange nameRange;

  /// The parameter list of the function, or `null` for a getter, which has
  /// none.
  final FormalParameterList? parameters;

  /// The initializers of a constructor, which run before its body. Empty
  /// for every other function.
  final List<ConstructorInitializer> initializers;

  /// The body of the function.
  final FunctionBody body;
}

/// Every function of [unit], in source order: a function comes before the
/// functions declared inside it.
List<FunctionSyntax> functionsOf(CompilationUnit unit) {
  final functions = <FunctionSyntax>[];
  unit.accept(_FunctionCollector(functions));
  return functions;
}

final class _FunctionCollector extends RecursiveAstVisitor<void> {
  _FunctionCollector(this._functions);

  final List<FunctionSyntax> _functions;

  @override
  void visitFunctionDeclaration(FunctionDeclaration node) {
    final function = node.functionExpression;
    _functions.add(
      FunctionSyntax._(
        nameRange: _rangeOf(node.name),
        parameters: function.parameters,
        body: function.body,
      ),
    );
    super.visitFunctionDeclaration(node);
  }

  @override
  void visitMethodDeclaration(MethodDeclaration node) {
    _functions.add(
      FunctionSyntax._(
        nameRange: _rangeOf(node.name),
        parameters: node.parameters,
        body: node.body,
      ),
    );
    super.visitMethodDeclaration(node);
  }

  @override
  void visitConstructorDeclaration(ConstructorDeclaration node) {
    if (node.body is! EmptyFunctionBody) {
      _functions.add(
        FunctionSyntax._(
          nameRange: node.errorRange,
          parameters: node.parameters,
          initializers: node.initializers,
          body: node.body,
        ),
      );
    }
    super.visitConstructorDeclaration(node);
  }

  @override
  void visitFunctionExpression(FunctionExpression node) {
    // The function expression of a declaration is that declaration's
    // function; every other one is a closure.
    if (node.parent is! FunctionDeclaration) {
      _functions.add(
        FunctionSyntax._(
          nameRange: _rangeOf(node.parameters ?? node.beginToken),
          parameters: node.parameters,
          body: node.body,
        ),
      );
    }
    super.visitFunctionExpression(node);
  }

  static SourceRange _rangeOf(SyntacticEntity entity) =>
      SourceRange(entity.offset, entity.length);
}
