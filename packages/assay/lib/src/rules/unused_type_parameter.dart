import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/visitor.dart';
import 'package:analyzer/dart/element/element.dart';
import 'package:assay/src/configuration/configuration.dart';
import 'package:assay/src/rule_core/resolved_unit.dart';
import 'package:assay/src/rule_core/rule.dart';
import 'package:assay/src/rule_core/rule_parameters.dart';
import 'package:assay/src/rule_core/tier.dart';
import 'package:assay/src/rule_core/violation.dart';

/// Reports each type parameter of a function or a method that neither its
/// signature nor its body uses: in `void log<T>(Object message)`, a call
/// `log<int>(x)` reads as if the type mattered, and it changes nothing.
///
/// A use is any mention of the type parameter itself, found by what the
/// name means and not by its spelling: in the return type, in the type of
/// a parameter, in the bound of another type parameter, or in the body, as
/// a type argument, a type test or a type literal. A type of the same name
/// elsewhere does not count as a use.
///
/// The rule judges functions, top-level and local, and methods. It leaves
/// alone:
///
/// - an override, with or without the annotation, which must keep the type
///   parameters of the member it overrides;
/// - a declaration without a body, an abstract or an external one, whose
///   type parameter an implementation may use;
/// - a type parameter named with underscores only.
///
/// A violation covers the name of the type parameter.
final class UnusedTypeParameter extends Rule {
  /// Creates the rule.
  const UnusedTypeParameter();

  @override
  String get name => 'unused_type_parameter';

  @override
  Tier get tier => Tier.advisory;

  @override
  RuleScope get scope => RuleScope.dart;

  @override
  Preset get lowestPreset => Preset.strict;

  @override
  String get message =>
      'This type parameter is used neither in the signature nor in the body, '
      'so a type argument for it changes nothing.';

  @override
  String get howToFix =>
      'Remove the type parameter, or use it where the type was meant.';

  @override
  List<Violation> violationsIn(ResolvedUnit unit, RuleParameters parameters) {
    final names = <TypeParameter>[];
    unit.unit.accept(_UnusedTypeParameterCollector(names));
    return [for (final parameter in names) violationAt(unit, parameter.name)];
  }
}

/// Collects the type parameters of functions and methods that nothing in
/// their declaration uses.
final class _UnusedTypeParameterCollector extends RecursiveAstVisitor<void> {
  _UnusedTypeParameterCollector(this._unused);

  final List<TypeParameter> _unused;

  @override
  void visitFunctionDeclaration(FunctionDeclaration node) {
    final function = node.functionExpression;
    if (_runsCode(function.body)) _judge(function.typeParameters, node);
    super.visitFunctionDeclaration(node);
  }

  @override
  void visitMethodDeclaration(MethodDeclaration node) {
    if (_runsCode(node.body) && !_isOverride(node)) {
      _judge(node.typeParameters, node);
    }
    super.visitMethodDeclaration(node);
  }

  void _judge(TypeParameterList? list, AstNode declaration) {
    final parameters = [
      for (final parameter in list?.typeParameters ?? const <TypeParameter>[])
        if (parameter.name.lexeme.replaceAll('_', '').isNotEmpty) parameter,
    ];
    if (parameters.isEmpty) return;
    final used = _UseCollector();
    declaration.accept(used);
    for (final parameter in parameters) {
      final element = parameter.declaredFragment?.element;
      if (element != null && !used.elements.contains(element)) {
        _unused.add(parameter);
      }
    }
  }

  static bool _runsCode(FunctionBody body) =>
      body is BlockFunctionBody || body is ExpressionFunctionBody;

  /// Whether [node] overrides a member of a superclass, a mixin or an
  /// interface of the type it is declared in.
  static bool _isOverride(MethodDeclaration node) {
    final member = node.declaredFragment?.element;
    if (member == null || member.isStatic) return false;
    final owner = member.enclosingElement;
    final name = Name.forElement(member);
    if (owner is! InterfaceElement || name == null) return false;
    return owner.getOverridden(name)?.isNotEmpty ?? false;
  }
}

/// Collects the type parameters that the nodes it visits mention.
final class _UseCollector extends RecursiveAstVisitor<void> {
  final Set<Element> elements = {};

  @override
  void visitNamedType(NamedType node) {
    if (node.element case final TypeParameterElement element) {
      elements.add(element);
    }
    super.visitNamedType(node);
  }

  @override
  void visitSimpleIdentifier(SimpleIdentifier node) {
    if (node.element case final TypeParameterElement element) {
      elements.add(element);
    }
  }
}
