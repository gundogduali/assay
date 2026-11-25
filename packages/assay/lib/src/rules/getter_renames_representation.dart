import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/visitor.dart';
import 'package:analyzer/dart/element/element.dart';
import 'package:analyzer/dart/element/type.dart';
import 'package:assay/src/configuration/configuration.dart' show Preset;
import 'package:assay/src/rule_core/resolved_unit.dart';
import 'package:assay/src/rule_core/rule.dart';
import 'package:assay/src/rule_core/rule_parameters.dart';
import 'package:assay/src/rule_core/tier.dart';
import 'package:assay/src/rule_core/violation.dart';

/// Reports a getter of an extension type that only gives back the public
/// representation field under another name:
/// `extension type Meters(int value) { int get meters => value; }`. The
/// same value then has two public names on one type, and every reader
/// and every caller has to find out that they are the same.
///
/// A getter counts whose body is the field and nothing else, `=> value`
/// or `{ return value; }`, and whose declared type, if it has one, is the
/// type of the field. Not reported: a private representation field,
/// `extension type Id._(String _text)`, with a public getter, which is how
/// the value is shown without its constructor; a getter of another type,
/// which views the value as that type; a getter with an annotation, such
/// as an alias kept `@Deprecated`; and a getter whose name a type the
/// extension type implements declares, which it has to have.
///
/// A violation covers the name of the getter. There is no fix: deleting
/// the getter or renaming the field each changes a public name, and which
/// one the callers should use is the author's call.
final class GetterRenamesRepresentation extends Rule {
  /// Creates the rule.
  const GetterRenamesRepresentation();

  @override
  String get name => 'getter_renames_representation';

  @override
  Tier get tier => Tier.advisory;

  @override
  RuleScope get scope => RuleScope.dart;

  @override
  Preset get lowestPreset => Preset.strict;

  @override
  String get message =>
      'This getter gives back the representation field under another name, '
      'so the same value has two public names.';

  @override
  String get howToFix =>
      'Keep one name: delete the getter, or name the representation field '
      'as the getter is named.';

  @override
  List<Violation> violationsIn(ResolvedUnit unit, RuleParameters parameters) {
    final getters = <MethodDeclaration>[];
    unit.unit.accept(_RenamingGetters(getters));
    return [for (final getter in getters) violationAt(unit, getter.name)];
  }
}

/// Collects each getter that renames the representation field of its
/// extension type.
final class _RenamingGetters extends RecursiveAstVisitor<void> {
  _RenamingGetters(this._getters);

  final List<MethodDeclaration> _getters;

  @override
  void visitExtensionTypeDeclaration(ExtensionTypeDeclaration node) {
    final type = node.declaredFragment?.element;
    final field = type?.representation;
    if (type != null && field != null && !field.isPrivate) {
      for (final member in node.body.members) {
        if (member is MethodDeclaration && _renames(member, field, type)) {
          _getters.add(member);
        }
      }
    }
    super.visitExtensionTypeDeclaration(node);
  }

  /// Whether [member] is a getter that gives back [field] of [type] under
  /// another name.
  static bool _renames(
    MethodDeclaration member,
    FieldElement field,
    ExtensionTypeElement type,
  ) {
    final name = member.name.lexeme;
    if (!member.isGetter || member.isStatic || name == field.name) {
      return false;
    }
    final declared = member.returnType?.type;
    return member.metadata.isEmpty &&
        (declared == null || declared == field.type) &&
        _returnsField(member.body, field) &&
        !_isDeclaredByInterface(type, name);
  }

  /// Whether [body] gives back [field] and does nothing else.
  static bool _returnsField(FunctionBody body, FieldElement field) {
    final returned = switch (body) {
      ExpressionFunctionBody(:final expression) => expression,
      BlockFunctionBody(
        block: Block(statements: [ReturnStatement(:final expression)]),
      ) =>
        expression,
      _ => null,
    };
    final read = returned?.unParenthesized;
    if (read is! SimpleIdentifier) return false;
    final element = read.element;
    return element is GetterElement && element.variable == field;
  }

  /// Whether a type that [type] implements has a member named [name].
  static bool _isDeclaredByInterface(ExtensionTypeElement type, String name) =>
      type.interfaces.any((interface) => _hasMember(interface, name));

  static bool _hasMember(InterfaceType interface, String name) =>
      interface.getGetter(name) != null ||
      interface.getMethod(name) != null ||
      interface.allSupertypes.any(
        (supertype) =>
            supertype.getGetter(name) != null ||
            supertype.getMethod(name) != null,
      );
}
