import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/visitor.dart';
import 'package:analyzer/dart/element/element.dart';
import 'package:assay/src/configuration/configuration.dart';
import 'package:assay/src/rule_core/resolved_unit.dart';
import 'package:assay/src/rule_core/rule.dart';
import 'package:assay/src/rule_core/rule_parameters.dart';
import 'package:assay/src/rule_core/tier.dart';
import 'package:assay/src/rule_core/violation.dart';

/// Reports each type parameter named like a type that the file uses or
/// declares: in `class Cache<Key> { ... }` of a file that uses the `Key` of
/// Flutter, `Key` inside the class means the type parameter, and code
/// written there for the other `Key` means something else than it reads.
///
/// A type counts when the file declares it, or names it somewhere without
/// an import prefix, outside the declaration that hides it. A name that is
/// in scope by an import but that the file never mentions is left alone,
/// and so is a type that the file names only with a prefix, `ui.Image`,
/// whose plain name the type parameter does not hide. A type parameter that
/// hides another type parameter is the SDK lint
/// `avoid_shadowing_type_parameters`'s.
///
/// A violation covers the name of the type parameter.
final class TypeParameterShadowsType extends Rule {
  /// Creates the rule.
  const TypeParameterShadowsType();

  @override
  String get name => 'type_parameter_shadows_type';

  @override
  Tier get tier => Tier.advisory;

  @override
  RuleScope get scope => RuleScope.dart;

  @override
  Preset get lowestPreset => Preset.strict;

  @override
  String get message =>
      'This type parameter has the name of a type this file uses, so inside '
      'its declaration the name means the parameter and not that type.';

  @override
  String get howToFix =>
      'Rename the type parameter to a name that no type of the file has, '
      'such as a single capital letter.';

  @override
  List<Violation> violationsIn(ResolvedUnit unit, RuleParameters parameters) {
    final types = _TypeNameCollector();
    unit.unit.accept(types);
    final shadowing = <TypeParameter>[];
    unit.unit.accept(_ShadowingCollector(shadowing, types.names));
    return [
      for (final parameter in shadowing) violationAt(unit, parameter.name),
    ];
  }
}

/// Collects the names of the types that a unit declares, and of those it
/// names without an import prefix.
final class _TypeNameCollector extends RecursiveAstVisitor<void> {
  final Set<String> names = {};

  @override
  void visitCompilationUnit(CompilationUnit node) {
    for (final declaration in node.declarations) {
      final element = declaration.declaredFragment?.element;
      final name = element?.name;
      if ((element is InterfaceElement || element is TypeAliasElement) &&
          name != null) {
        names.add(name);
      }
    }
    super.visitCompilationUnit(node);
  }

  @override
  void visitNamedType(NamedType node) {
    final element = node.element;
    if (node.importPrefix == null &&
        (element is InterfaceElement || element is TypeAliasElement)) {
      names.add(node.name.lexeme);
    }
    super.visitNamedType(node);
  }
}

/// Collects the type parameters named like one of the types of a unit.
final class _ShadowingCollector extends RecursiveAstVisitor<void> {
  _ShadowingCollector(this._shadowing, this._typeNames);

  final List<TypeParameter> _shadowing;
  final Set<String> _typeNames;

  @override
  void visitTypeParameter(TypeParameter node) {
    if (_typeNames.contains(node.name.lexeme)) _shadowing.add(node);
    super.visitTypeParameter(node);
  }
}
