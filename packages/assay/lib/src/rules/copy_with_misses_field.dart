import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/visitor.dart';
import 'package:analyzer/dart/element/element.dart';
import 'package:analyzer/dart/element/type.dart';
import 'package:assay/src/configuration/configuration.dart';
import 'package:assay/src/rule_core/resolved_unit.dart';
import 'package:assay/src/rule_core/rule.dart';
import 'package:assay/src/rule_core/rule_parameters.dart';
import 'package:assay/src/rule_core/tier.dart';
import 'package:assay/src/rule_core/violation.dart';
import 'package:assay/src/rules/field_parameters.dart';
import 'package:assay/src/rules/flutter_types.dart';

/// Reports the creation in a `copyWith` that leaves out an optional
/// parameter of the constructor it calls where that parameter stores a
/// field: the copy gets the parameter's default, not the value of the
/// object it copies.
///
/// ```dart
/// Item copyWith({String? label}) => Item(id: id, label: label);
/// ```
///
/// Here the `count` of every copy is reset to the constructor's default.
/// The miss appears when a field is added to the constructor and `copyWith`
/// is not updated.
///
/// A `copyWith` is an instance method of that name of a class, or of an
/// extension on a class, whose body creates exactly one object of that
/// class. A parameter stores a field when it is a field formal parameter
/// or a super parameter whose chain ends at one. The key of a Flutter
/// widget, which a copy is not meant to share, and a deprecated parameter,
/// which names a value another parameter carries, are left out. A parameter that
/// `copyWith` does not take but passes on, `id: id`, is left out of the
/// change on purpose and is not reported; only a parameter the creation
/// does not pass at all is. A `copyWith` that creates no object of the
/// class, or more than one, is not looked at:
/// generated code such as the `copyWith` of a `freezed` class lives in its
/// generated part, which is not judged.
///
/// A violation covers the name of the constructor in the creation.
final class CopyWithMissesField extends Rule {
  /// Creates the rule.
  const CopyWithMissesField();

  @override
  String get name => 'copy_with_misses_field';

  @override
  Tier get tier => Tier.advisory;

  @override
  RuleScope get scope => RuleScope.dart;

  @override
  Preset get lowestPreset => Preset.strict;

  @override
  String get message =>
      'This copy does not pass a value the constructor stores in a field, '
      'so the copy gets the default of that parameter instead of the value '
      'of the object it copies.';

  @override
  String get howToFix =>
      'Pass every optional parameter of the constructor that stores a '
      'field: the new value, or the one of this object.';

  @override
  List<Violation> violationsIn(ResolvedUnit unit, RuleParameters parameters) {
    final names = <ConstructorName>[];
    unit.unit.accept(_IncompleteCopies(names));
    return [for (final name in names) violationAt(unit, name)];
  }
}

/// Collects the constructor name of each creation in a `copyWith` that
/// leaves out a parameter storing a field.
final class _IncompleteCopies extends RecursiveAstVisitor<void> {
  _IncompleteCopies(this._names);

  final List<ConstructorName> _names;

  @override
  void visitMethodDeclaration(MethodDeclaration node) {
    if (node.name.lexeme != 'copyWith' || node.isStatic || node.isGetter) {
      return;
    }
    final owner = _ownerOf(node);
    if (owner == null) return;
    final creations = <InstanceCreationExpression>[];
    node.body.accept(_Creations(owner, creations));
    if (creations case [final creation] when _missesField(creation)) {
      _names.add(creation.constructorName);
    }
  }

  /// The class whose objects the `copyWith` [node] copies: the class it is
  /// declared in, or the class an extension it is declared in extends.
  static InterfaceElement? _ownerOf(MethodDeclaration node) =>
      switch (node.declaredFragment?.element.enclosingElement) {
        final ClassElement owner => owner,
        ExtensionElement(:final InterfaceType extendedType) =>
          extendedType.element,
        _ => null,
      };

  /// Whether [creation] leaves out an optional parameter of its
  /// constructor that stores a field.
  static bool _missesField(InstanceCreationExpression creation) {
    final constructor = creation.constructorName.element;
    if (constructor == null) return false;
    final arguments = creation.argumentList.arguments;
    final named = {
      for (final argument in arguments.whereType<NamedArgument>())
        argument.name.lexeme,
    };
    final positional = arguments
        .where((argument) => argument is! NamedArgument)
        .length;
    for (final (index, parameter) in constructor.formalParameters.indexed) {
      final isLeftOut = parameter.isNamed
          ? !named.contains(parameter.name)
          : parameter.isOptionalPositional && index >= positional;
      if (isLeftOut && parameter.isOptional && _isCopied(parameter)) {
        return true;
      }
    }
    return false;
  }
}

/// Whether a copy is expected to carry the value of [parameter], an
/// optional parameter of a constructor: it stores a field, which is not
/// the key of a Flutter widget, and it is not deprecated.
bool _isCopied(FormalParameterElement parameter) {
  final field = fieldStoredBy(parameter);
  if (field == null || parameter.metadata.hasDeprecated) return false;
  final owner = field.enclosingElement;
  return !(field.name == 'key' &&
      owner is InterfaceElement &&
      isFlutterClass(owner, 'Widget'));
}

/// Collects each creation of an object of one class in the nodes it
/// visits.
final class _Creations extends RecursiveAstVisitor<void> {
  _Creations(this._owner, this._creations);

  final InterfaceElement _owner;
  final List<InstanceCreationExpression> _creations;

  @override
  void visitInstanceCreationExpression(InstanceCreationExpression node) {
    if (node.constructorName.element?.enclosingElement.baseElement ==
        _owner.baseElement) {
      _creations.add(node);
    }
    super.visitInstanceCreationExpression(node);
  }
}
