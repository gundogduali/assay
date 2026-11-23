import 'package:analyzer/dart/ast/ast.dart';
import 'package:assay/assay.dart';

/// The name the metric report gives [function].
///
/// A top-level function is named by its name, and a member by its class
/// and its name, as `Cart.total`; a constructor by its class and its own
/// name where it has one, as `Cart` or `Cart.empty`. A local function is
/// named by its name and the function it is declared in, as
/// `isAsked in Engine.judge`, and a closure by that function alone, as
/// `closure in Engine.judge`. A closure that no function holds is named by
/// the variable or the field it initializes, and else is `closure`.
String nameOfFunction(FunctionSyntax function) =>
    _nameOf(function.body.parent) ?? 'closure';

/// The name the metric report gives [declaration]: its own, and for an
/// extension that has none, `extension on` and the type it extends.
String nameOfClass(ClassSyntax declaration) =>
    _typeNameOf(declaration.declaration) ?? 'extension';

/// The name of [node] when it declares a function or a variable, else of
/// the nearest such node above it; `null` when there is none.
String? _nameOf(AstNode? node) => switch (node) {
  null || CompilationUnit() => null,
  MethodDeclaration(:final name) => _inType(node, name.lexeme),
  ConstructorDeclaration(:final name) => _inType(node, name?.lexeme),
  FunctionExpression(parent: FunctionDeclaration(:final name, :final parent))
      when parent is CompilationUnit =>
    name.lexeme,
  FunctionExpression(parent: final FunctionDeclaration declaration) => _within(
    declaration.name.lexeme,
    declaration.parent,
  ),
  FunctionExpression() => _within('closure', node.parent),
  VariableDeclaration(
    :final name,
    parent: VariableDeclarationList(:final parent),
  )
      when parent is FieldDeclaration =>
    _inType(parent, name.lexeme),
  VariableDeclaration(:final name)
      when node.parent?.parent is TopLevelVariableDeclaration =>
    name.lexeme,
  _ => _nameOf(node.parent),
};

/// [name] in the nearest function or variable at or above [node], or
/// [name] alone when there is none.
String _within(String name, AstNode? node) => switch (_nameOf(node)) {
  final outer? => '$name in $outer',
  null => name,
};

/// [name], a member of the class [member] is declared in, as that class
/// names it; the class alone when [name] is `null`.
String _inType(AstNode member, String? name) {
  final type = _typeNameOf(member.parent?.parent) ?? '?';
  return name == null ? type : '$type.$name';
}

String? _typeNameOf(AstNode? declaration) => switch (declaration) {
  ClassDeclaration(:final namePart) ||
  EnumDeclaration(:final namePart) ||
  ExtensionTypeDeclaration(:final namePart) => namePart.typeName.lexeme,
  MixinDeclaration(:final name) => name.lexeme,
  ExtensionDeclaration(name: final name?) => name.lexeme,
  ExtensionDeclaration(:final onClause?) =>
    'extension on ${onClause.extendedType.toSource()}',
  _ => null,
};
