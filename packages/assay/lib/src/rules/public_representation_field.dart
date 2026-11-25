import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/token.dart';
import 'package:analyzer/dart/ast/visitor.dart';
import 'package:analyzer/dart/element/element.dart';
import 'package:analyzer/dart/element/type_system.dart';
import 'package:assay/src/configuration/configuration.dart' show Preset;
import 'package:assay/src/rule_core/resolved_unit.dart';
import 'package:assay/src/rule_core/rule.dart';
import 'package:assay/src/rule_core/rule_parameters.dart';
import 'package:assay/src/rule_core/tier.dart';
import 'package:assay/src/rule_core/violation.dart';

/// Reports the representation field of a public extension type when the
/// field is public: `extension type UserId(String value) {}`, where any
/// code can read `id.value` and go on with a plain `String`.
///
/// An extension type gives a value a type of its own, with only the
/// members the type declares. A public representation field hands the
/// wrapped value to every caller, so code reaches around the members of
/// the type, and once it does the type can no longer change what it
/// wraps. A private field, `UserId(String _value)`, keeps the value
/// within the library of the type.
///
/// Not reported: a private extension type, which code outside its library
/// does not name, and an extension type that implements its
/// representation type or a supertype of it other than `Object`: such a
/// type shows the members of its value on purpose, and its field hides
/// nothing.
///
/// A violation covers the name of the field. There is no fix: making the
/// field private breaks every read of it outside the library, which are
/// the reads the rule is about.
final class PublicRepresentationField extends Rule {
  /// Creates the rule.
  const PublicRepresentationField();

  @override
  String get name => 'public_representation_field';

  @override
  Tier get tier => Tier.advisory;

  @override
  RuleScope get scope => RuleScope.dart;

  @override
  Preset get lowestPreset => Preset.strict;

  @override
  String get message =>
      'This representation field is public, so any code can take the '
      'wrapped value out and go around the members of the type.';

  @override
  String get howToFix =>
      'Give the field a private name and offer what callers need as members '
      'of the type.';

  @override
  List<Violation> violationsIn(ResolvedUnit unit, RuleParameters parameters) {
    final names = <Token>[];
    unit.unit.accept(_PublicRepresentations(names, unit.typeSystem));
    return [for (final name in names) violationAt(unit, name)];
  }
}

/// Collects the name of each public representation field of a public
/// extension type that does not show its representation.
final class _PublicRepresentations extends RecursiveAstVisitor<void> {
  _PublicRepresentations(this._names, this._types);

  final List<Token> _names;
  final TypeSystem _types;

  @override
  void visitExtensionTypeDeclaration(ExtensionTypeDeclaration node) {
    final type = node.declaredFragment?.element;
    final constructor = node.namePart;
    if (type != null &&
        !type.isPrivate &&
        !type.representation.isPrivate &&
        !_showsRepresentation(type) &&
        constructor is PrimaryConstructorDeclaration) {
      final name = constructor.formalParameters.parameters.firstOrNull?.name;
      if (name != null) _names.add(name);
    }
    super.visitExtensionTypeDeclaration(node);
  }

  /// Whether [type] implements its representation type or a supertype of
  /// it other than `Object`.
  bool _showsRepresentation(ExtensionTypeElement type) {
    final represented = type.representation.type;
    return type.interfaces.any(
      (interface) =>
          !interface.isDartCoreObject &&
          _types.isSubtypeOf(represented, interface),
    );
  }
}
