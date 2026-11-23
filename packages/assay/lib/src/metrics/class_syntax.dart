import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/token.dart';
import 'package:analyzer/source/source_range.dart';
import 'package:meta/meta.dart';

/// The kind of declaration a class is: what a metric of a class is computed
/// for.
enum ClassKind {
  /// A class.
  classDeclaration('class'),

  /// A mixin.
  mixinDeclaration('mixin'),

  /// An extension.
  extensionDeclaration('extension'),

  /// An enum.
  enumDeclaration('enum'),

  /// An extension type.
  extensionTypeDeclaration('extension type');

  const ClassKind(this.keyword);

  /// The keyword the declaration starts with, as Dart writes it.
  final String keyword;
}

/// The syntax of one class: what the metrics of a class are computed from.
///
/// A class is a declaration that has members of its own: a class, a mixin,
/// an extension, an enum or an extension type. A class alias such as
/// `class C = B with M;` declares no member and is not one.
@immutable
final class ClassSyntax {
  const ClassSyntax._({
    required this.declaration,
    required this.kind,
    required this.name,
    required this.nameRange,
    required this.members,
  });

  /// The declaration of the class.
  final CompilationUnitMember declaration;

  /// The kind of the declaration.
  final ClassKind kind;

  /// The name of the declaration, or `null` for an extension that has none.
  final String? name;

  /// Where the class is named: its name, and for an extension that has no
  /// name its keyword `extension`.
  final SourceRange nameRange;

  /// The members the class declares, in source order. The values of an enum
  /// are not among them.
  final List<ClassMember> members;
}

/// Every class of [unit], in source order.
List<ClassSyntax> classesOf(CompilationUnit unit) => [
  for (final declaration in unit.declarations) ?_classOf(declaration),
];

ClassSyntax? _classOf(CompilationUnitMember declaration) {
  final (kind, members) = switch (declaration) {
    ClassDeclaration(:final body) => (ClassKind.classDeclaration, body.members),
    MixinDeclaration(:final body) => (ClassKind.mixinDeclaration, body.members),
    ExtensionDeclaration(:final body) => (
      ClassKind.extensionDeclaration,
      body.members,
    ),
    EnumDeclaration(:final body) => (ClassKind.enumDeclaration, body.members),
    ExtensionTypeDeclaration(:final body) => (
      ClassKind.extensionTypeDeclaration,
      body.members,
    ),
    _ => (null, const <ClassMember>[]),
  };
  final name = _nameOf(declaration);
  // An extension that has no name is placed at its keyword.
  final placed =
      name ??
      switch (declaration) {
        ExtensionDeclaration(:final extensionKeyword) => extensionKeyword,
        _ => null,
      };
  if (kind == null || placed == null) return null;
  return ClassSyntax._(
    declaration: declaration,
    kind: kind,
    name: name?.lexeme,
    nameRange: SourceRange(placed.offset, placed.length),
    members: members,
  );
}

/// The name of [declaration], or `null` when it has none.
Token? _nameOf(CompilationUnitMember declaration) => switch (declaration) {
  ClassDeclaration(:final namePart) ||
  EnumDeclaration(:final namePart) ||
  ExtensionTypeDeclaration(:final namePart) => namePart.typeName,
  MixinDeclaration(:final name) => name,
  ExtensionDeclaration(:final name) => name,
  _ => null,
};
