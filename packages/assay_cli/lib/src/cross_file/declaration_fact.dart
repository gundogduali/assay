import 'package:assay/assay.dart';
import 'package:meta/meta.dart';

/// The kinds of declaration that the cross-file checks keep of a file, as
/// a result names them.
enum DeclarationKind {
  /// A class, a class alias among them.
  classType('class'),

  /// A mixin.
  mixinType('mixin'),

  /// An enum.
  enumType('enum'),

  /// An extension, with a name or without one.
  extension('extension'),

  /// An extension type.
  extensionType('extension type'),

  /// A type alias.
  typeAlias('type alias'),

  /// A top-level function.
  function('function'),

  /// A top-level variable.
  variable('variable'),

  /// A getter, top-level or a member.
  getter('getter'),

  /// A setter, top-level or a member.
  setter('setter'),

  /// A method, static or not.
  method('method'),

  /// A field, static or not.
  field('field'),

  /// A constructor with a name.
  constructor('constructor'),

  /// A value of an enum.
  enumValue('enum value');

  const DeclarationKind(this.label);

  /// How a result names the kind.
  final String label;
}

/// One declaration of a file, as the cross-file pass keeps it.
@immutable
final class DeclarationFact {
  /// Creates the declaration known by [key], of [kind], whose own name is
  /// [simpleName] and which a result names [name], and whose name stands
  /// at [range].
  const DeclarationFact({
    required this.key,
    required this.kind,
    required this.simpleName,
    required this.name,
    required this.range,
    this.container,
    this.isKeptAlive = false,
    this.reportedBySdk,
  });

  /// The key by which every file of the project knows the declaration.
  final String key;

  /// What kind of declaration it is.
  final DeclarationKind kind;

  /// The declaration's own name, without its type in front; empty for an
  /// extension without a name.
  final String simpleName;

  /// The name of the declaration as a result names it: a member with the
  /// name of its type or extension in front, as `Cart.total`, and an
  /// extension without a name by the type it extends.
  final String name;

  /// Where the declaration's name stands in its file; for an extension
  /// without a name, its keyword.
  final ViolationRange range;

  /// The key of the type or extension the declaration is a member of, or
  /// `null` for a top-level declaration.
  final String? container;

  /// Whether the declaration is kept alive although nothing that the pass
  /// can see refers to it: by `@pragma('vm:entry-point')`, by an
  /// annotation that code generation or a framework reads (see
  /// `keepsAlive`), or as a constructor named `_` without parameters,
  /// which is there to keep a class from being made or extended outside
  /// its library.
  final bool isKeptAlive;

  /// The warning of the analyzer that reports the declaration where
  /// nothing in its library uses it, `unused_element` or `unused_field`,
  /// or `null` where the analyzer judges no declaration of its kind and
  /// place (see `SdkUnusedCode`).
  final SdkDiagnostic? reportedBySdk;

  /// Whether the declaration's own name is public. An extension without a
  /// name is not: nothing outside its library can name it.
  bool get isPublic => simpleName.isNotEmpty && !simpleName.startsWith('_');
}
