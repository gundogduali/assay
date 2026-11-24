import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/token.dart';
import 'package:analyzer/dart/ast/visitor.dart';
import 'package:analyzer/dart/element/element.dart';
import 'package:analyzer/dart/element/nullability_suffix.dart';
import 'package:analyzer/dart/element/type.dart';
import 'package:assay/src/configuration/configuration.dart';
import 'package:assay/src/rule_core/resolved_unit.dart';
import 'package:assay/src/rule_core/rule.dart';
import 'package:assay/src/rule_core/rule_parameters.dart';
import 'package:assay/src/rule_core/tier.dart';
import 'package:assay/src/rule_core/violation.dart';

/// Reports an instance member of an extension that the type it extends
/// already has: `extension on String { int get length => 0; }`. A call on
/// a value of the type, `text.length`, always reaches the type's own
/// member, so the extension's is never called that way and nothing says
/// so.
///
/// A getter or a method counts where the type has a getter or a method of
/// that name, a setter where it has a setter of that name, an operator
/// where it has that operator; a private name only where the type's member
/// is of the same library. Silent:
///
/// - a static member, which is reached through the extension's name;
/// - an extension on a nullable type, on which the type's members cannot
///   be called (`String?` has no `length` to call), and one on a type
///   parameter, a function type or a record type;
/// - a member of an unnamed or a private extension that nothing in its file
///   refers to, which is the analyzer's `unused_element`;
/// - a member named like a member of `Object`, which the analyzer reports
///   as an error of its own.
///
/// A violation covers the name of the member.
final class UnreachableExtensionMember extends Rule {
  /// Creates the rule.
  const UnreachableExtensionMember();

  @override
  String get name => 'unreachable_extension_member';

  @override
  Tier get tier => Tier.advisory;

  @override
  RuleScope get scope => RuleScope.dart;

  @override
  Preset get lowestPreset => Preset.recommended;

  @override
  String get message =>
      'The extended type has a member of this name, which a call on a value '
      'of the type always reaches, so this extension member is never called '
      'that way.';

  @override
  String get howToFix =>
      'Give the extension member a name the type does not have, or remove '
      'it.';

  @override
  List<Violation> violationsIn(ResolvedUnit unit, RuleParameters parameters) {
    final names = <Token>[];
    final referred = <Element>{};
    unit.unit.accept(_Referred(referred));
    unit.unit.accept(_Shadowed(unit, referred, names));
    return [for (final name in names) violationAt(unit, name)];
  }
}

/// Collects the name of each extension member the extended type shadows.
final class _Shadowed extends RecursiveAstVisitor<void> {
  _Shadowed(this._unit, this._referred, this._names);

  final ResolvedUnit _unit;

  /// Every element a name of the file refers to.
  final Set<Element> _referred;

  final List<Token> _names;

  @override
  void visitExtensionDeclaration(ExtensionDeclaration node) {
    final extension = node.declaredFragment?.element;
    final extended = extension?.extendedType;
    if (extension == null ||
        extended is! InterfaceType ||
        extended.nullabilitySuffix != NullabilitySuffix.none) {
      return;
    }
    final isPublic = extension.name?.startsWith('_') == false;
    for (final member in node.body.members.whereType<MethodDeclaration>()) {
      if (!member.isStatic &&
          (isPublic || _isReferred(member)) &&
          _typeHas(extended, member)) {
        _names.add(member.name);
      }
    }
  }

  bool _isReferred(MethodDeclaration member) =>
      _referred.contains(member.declaredFragment?.element);

  /// Whether [type] has a member that a call of [member] on a value of
  /// it reaches instead.
  bool _typeHas(InterfaceType type, MethodDeclaration member) {
    final lexeme = member.name.lexeme;
    final name = Name.forLibrary(
      _unit.libraryElement,
      member.isSetter ? '$lexeme=' : lexeme,
    );
    final object = _unit.typeProvider.objectType.element;
    return object.getInterfaceMember(name) == null &&
        type.element.getInterfaceMember(name) != null;
  }
}

/// Collects every element a name of the nodes it visits refers to.
final class _Referred extends RecursiveAstVisitor<void> {
  _Referred(this._elements);

  final Set<Element> _elements;

  @override
  void visitSimpleIdentifier(SimpleIdentifier node) {
    _add(node.element);
    super.visitSimpleIdentifier(node);
  }

  @override
  void visitAssignmentExpression(AssignmentExpression node) {
    _add(node.writeElement);
    super.visitAssignmentExpression(node);
  }

  void _add(Element? element) {
    if (element == null) return;
    _elements.add(element.baseElement);
    if (element case PropertyAccessorElement(:final variable)) {
      _elements.add(variable.baseElement);
    }
  }
}
