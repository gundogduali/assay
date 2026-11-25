import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/visitor.dart';

/// The names that a bare name in [member], an instance method or a
/// constructor, can be without reading or writing a member of `this`: the
/// names declared for its code, the static members of its type and the
/// top-level declarations of its file.
///
/// The names declared for its code are its parameters, and the local
/// variables, local functions and parameters of closures anywhere in it.
/// Where in the member a name is declared is not looked at: a name declared
/// anywhere in it is taken for a local one everywhere in it. A name that a
/// file imports is not known: it is taken for a member of `this`.
Set<String> namesNotOnThis(ClassMember member) {
  final names = _LocalNames();
  member.accept(names);
  return {
    ...names.found,
    ...?member.parent?.childEntities.whereType<ClassMember>().expand(
      _staticNamesOf,
    ),
    ...?member.thisOrAncestorOfType<CompilationUnit>()?.declarations.expand(
      _topLevelNamesOf,
    ),
  };
}

Iterable<String> _staticNamesOf(ClassMember member) => switch (member) {
  MethodDeclaration(isStatic: true, :final name) => [name.lexeme],
  FieldDeclaration(isStatic: true, :final fields) => [
    for (final field in fields.variables) field.name.lexeme,
  ],
  _ => const [],
};

Iterable<String> _topLevelNamesOf(CompilationUnitMember declaration) =>
    switch (declaration) {
      FunctionDeclaration(:final name) => [name.lexeme],
      TopLevelVariableDeclaration(:final variables) => [
        for (final variable in variables.variables) variable.name.lexeme,
      ],
      _ => const [],
    };

/// The closures in [expression] that no other closure in it holds.
List<FunctionExpression> outermostClosuresIn(Expression expression) {
  final closures = _OutermostClosures();
  expression.accept(closures);
  return closures.found;
}

final class _LocalNames extends GeneralizingAstVisitor<void> {
  final found = <String>{};

  @override
  void visitFormalParameter(FormalParameter node) {
    if (node.name case final name?) found.add(name.lexeme);
    super.visitFormalParameter(node);
  }

  @override
  void visitVariableDeclaration(VariableDeclaration node) {
    found.add(node.name.lexeme);
    super.visitVariableDeclaration(node);
  }

  @override
  void visitDeclaredIdentifier(DeclaredIdentifier node) {
    found.add(node.name.lexeme);
    super.visitDeclaredIdentifier(node);
  }

  @override
  void visitCatchClauseParameter(CatchClauseParameter node) {
    found.add(node.name.lexeme);
    super.visitCatchClauseParameter(node);
  }

  @override
  void visitDeclaredVariablePattern(DeclaredVariablePattern node) {
    found.add(node.name.lexeme);
    super.visitDeclaredVariablePattern(node);
  }

  @override
  void visitFunctionDeclaration(FunctionDeclaration node) {
    found.add(node.name.lexeme);
    super.visitFunctionDeclaration(node);
  }
}

final class _OutermostClosures extends RecursiveAstVisitor<void> {
  final found = <FunctionExpression>[];

  @override
  void visitFunctionExpression(FunctionExpression node) => found.add(node);
}
