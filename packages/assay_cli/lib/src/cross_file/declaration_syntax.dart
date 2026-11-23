import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/token.dart';
import 'package:assay_cli/src/cross_file/declaration_fact.dart';

/// The name and the kind of [node] when it is a declaration that the
/// cross-file checks keep: a top-level type, extension, type alias,
/// function or variable, or a member of a type or an extension; `null` for
/// every other declaration.
///
/// An operator and a constructor without a name are not kept: an operator
/// is used through an expression that does not name it, and a constructor
/// without a name is called also where no code names it, from the
/// constructor of a subclass.
({Token name, DeclarationKind kind})? declarationSyntaxOf(Declaration node) =>
    switch (node) {
      CompilationUnitMember() => _typeSyntaxOf(node) ?? _topLevelSyntaxOf(node),
      ClassMember() || EnumConstantDeclaration() => _memberSyntaxOf(node),
      VariableDeclaration(:final name) => switch (node.parent?.parent) {
        FieldDeclaration() => (name: name, kind: DeclarationKind.field),
        TopLevelVariableDeclaration() => (
          name: name,
          kind: DeclarationKind.variable,
        ),
        _ => null,
      },
      _ => null,
    };

/// The name and the kind of [node] when it declares a type or an
/// extension.
({Token name, DeclarationKind kind})? _typeSyntaxOf(
  CompilationUnitMember node,
) => switch (node) {
  ClassDeclaration(:final namePart) => (
    name: namePart.typeName,
    kind: DeclarationKind.classType,
  ),
  ClassTypeAlias(:final name) => (name: name, kind: DeclarationKind.classType),
  MixinDeclaration(:final name) => (
    name: name,
    kind: DeclarationKind.mixinType,
  ),
  EnumDeclaration(:final namePart) => (
    name: namePart.typeName,
    kind: DeclarationKind.enumType,
  ),
  ExtensionDeclaration(:final name, :final extensionKeyword) => (
    name: name ?? extensionKeyword,
    kind: DeclarationKind.extension,
  ),
  ExtensionTypeDeclaration(:final namePart) => (
    name: namePart.typeName,
    kind: DeclarationKind.extensionType,
  ),
  _ => null,
};

/// The name and the kind of [node] when it declares a type alias or a
/// top-level function.
({Token name, DeclarationKind kind})? _topLevelSyntaxOf(
  CompilationUnitMember node,
) => switch (node) {
  TypeAlias(:final name) => (name: name, kind: DeclarationKind.typeAlias),
  FunctionDeclaration(:final name) => (
    name: name,
    kind: _kindOfFunction(node, DeclarationKind.function),
  ),
  _ => null,
};

/// The name and the kind of [node], a member, when the checks keep it.
({Token name, DeclarationKind kind})? _memberSyntaxOf(Declaration node) =>
    switch (node) {
      MethodDeclaration(isOperator: true) => null,
      MethodDeclaration(:final name) => (
        name: name,
        kind: _kindOfFunction(node, DeclarationKind.method),
      ),
      ConstructorDeclaration(:final name?) => (
        name: name,
        kind: DeclarationKind.constructor,
      ),
      EnumConstantDeclaration(:final name) => (
        name: name,
        kind: DeclarationKind.enumValue,
      ),
      _ => null,
    };

/// Whether [node] is a declaration whose body the cross-file checks tell
/// apart from the rest of its file, so that what it refers to from inside
/// itself does not count as a use of it: every declaration of the top
/// level, every member, every variable of either.
bool isScopeOfUses(Declaration node) => switch (node) {
  CompilationUnitMember() || ClassMember() || EnumConstantDeclaration() => true,
  VariableDeclaration() => switch (node.parent?.parent) {
    FieldDeclaration() || TopLevelVariableDeclaration() => true,
    _ => false,
  },
  _ => false,
};

DeclarationKind _kindOfFunction(AstNode node, DeclarationKind otherwise) =>
    switch (node) {
      FunctionDeclaration(isGetter: true) ||
      MethodDeclaration(isGetter: true) => DeclarationKind.getter,
      FunctionDeclaration(isSetter: true) ||
      MethodDeclaration(isSetter: true) => DeclarationKind.setter,
      _ => otherwise,
    };

/// Whether [node] is a constructor named `_` without parameters: the one
/// that keeps a class from being made, or extended, outside its library,
/// and that nothing is meant to call.
bool isPrivateGuard(Declaration node) => switch (node) {
  ConstructorDeclaration(name: Token(lexeme: '_'), :final parameters) =>
    parameters.parameters.isEmpty,
  _ => false,
};

/// The annotations written on [node]: for a variable, those of the
/// declaration that holds it.
List<Annotation> metadataOf(Declaration node) => switch (node) {
  VariableDeclaration(parent: VariableDeclarationList(:final parent?)) =>
    parent is AnnotatedNode ? parent.metadata : node.metadata,
  _ => node.metadata,
};

/// Whether [annotation] keeps the declaration it is written on alive,
/// although nothing that can be seen in the project refers to it.
///
/// `@pragma('vm:entry-point')` does, for the Dart VM calls the declaration
/// from outside Dart. So does an annotation from anywhere but the Dart SDK,
/// the package `meta` and Flutter: such an annotation is read by a code
/// generator (`@JsonSerializable`, `@freezed`, `@riverpod`,
/// `@injectable`, a route of a router) or by a framework, which then calls
/// the declaration from code the pass cannot always see, generated code
/// that is not on disk. Of Flutter's own annotations, a widget preview
/// does too, which the Flutter tool finds. An annotation whose element is
/// not known, as one from a package that cannot be resolved, keeps alive
/// as well.
bool keepsAlive(Annotation annotation) {
  if (isEntryPointAnnotation(annotation)) return true;
  final uri = annotation.element?.library?.uri;
  if (uri == null) return true;
  if (uri.isScheme('dart')) return false;
  if (!uri.isScheme('package')) return true;
  return switch (uri.pathSegments) {
    ['meta', ...] => false,
    ['flutter', ...final rest] => rest.any(_isWidgetPreview),
    _ => true,
  };
}

bool _isWidgetPreview(String segment) => segment.startsWith('widget_preview');

/// Whether [annotation] is `@pragma('vm:entry-point')`, with or without a
/// second argument.
bool isEntryPointAnnotation(Annotation annotation) =>
    _entryPoint.hasMatch(annotation.toSource());

final _entryPoint = RegExp(r'''^@pragma\(\s*(['"])vm:entry-point\1''');
