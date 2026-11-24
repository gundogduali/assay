import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/visitor.dart';
import 'package:analyzer/dart/constant/value.dart';
import 'package:analyzer/dart/element/element.dart';
import 'package:assay/src/configuration/configuration.dart';
import 'package:assay/src/rule_core/resolved_unit.dart';
import 'package:assay/src/rule_core/rule.dart';
import 'package:assay/src/rule_core/rule_parameters.dart';
import 'package:assay/src/rule_core/tier.dart';
import 'package:assay/src/rule_core/violation.dart';

/// Reports an optional parameter of an overriding method whose default
/// differs from the default of the member it overrides.
///
/// A missing argument gets the default of the method that runs, whatever
/// the type the call is written against. A call through the base type
/// therefore gets a value its signature does not show: code written and
/// read against `render(text, width: 80)` runs with the override's 40.
///
/// A named parameter is matched by its name, an optional positional one by
/// its place. The two defaults are compared as constant values, so two
/// spellings of one value, `const Duration(seconds: 60)` and
/// `Duration(minutes: 1)`, are the same default; where one of them cannot
/// be evaluated nothing is reported. An override that writes no default
/// has the default null, which differs from a default the base gives; a
/// base that writes no default leaves the override free to choose one.
/// Every member the method overrides is compared, of superclasses, mixins
/// and interfaces alike, found by element and not by name. A parameter
/// that the body of the override never reads is silent: its default
/// changes nothing.
///
/// A violation covers the parameter.
final class OverrideChangesDefaultValue extends Rule {
  /// Creates the rule.
  const OverrideChangesDefaultValue();

  @override
  String get name => 'override_changes_default_value';

  @override
  Tier get tier => Tier.advisory;

  @override
  RuleScope get scope => RuleScope.dart;

  @override
  Preset get lowestPreset => Preset.recommended;

  @override
  String get message =>
      'This parameter has another default than in the member it overrides, '
      'so a call written against that member gets a value its signature '
      'does not show.';

  @override
  String get howToFix =>
      'Give the parameter the default of the member it overrides, or change '
      'the default there as well.';

  @override
  List<Violation> violationsIn(ResolvedUnit unit, RuleParameters parameters) {
    final changed = <FormalParameter>[];
    unit.unit.accept(_ChangedDefaults(changed));
    return [for (final parameter in changed) violationAt(unit, parameter)];
  }
}

/// Collects each optional parameter of an override whose default differs
/// from the default of an overridden member.
final class _ChangedDefaults extends RecursiveAstVisitor<void> {
  _ChangedDefaults(this._changed);

  final List<FormalParameter> _changed;

  @override
  void visitMethodDeclaration(MethodDeclaration node) {
    final overridden = _overriddenBy(node);
    if (overridden.isEmpty) return;
    final read = _readIn(node.body);
    for (final (index, parameter)
        in (node.parameters?.parameters ?? const <FormalParameter>[]).indexed) {
      final element = parameter.declaredFragment?.element;
      if (element == null ||
          !element.isOptional ||
          (read != null && !read.contains(element))) {
        continue;
      }
      final counterparts = [
        for (final member in overridden)
          ?_counterpartIn(member, element, index),
      ];
      if (counterparts.any((base) => _differ(element, base))) {
        _changed.add(parameter);
      }
    }
  }

  /// The elements that [body] refers to, or `null` for a body that runs no
  /// code, an abstract or an external one.
  static Set<Element>? _readIn(FunctionBody body) {
    if (body is! BlockFunctionBody && body is! ExpressionFunctionBody) {
      return null;
    }
    final read = <Element>{};
    body.accept(_Referred(read));
    return read;
  }

  /// The members [node] overrides.
  static List<ExecutableElement> _overriddenBy(MethodDeclaration node) {
    final member = node.declaredFragment?.element;
    if (member == null || member.isStatic) return const [];
    final owner = member.enclosingElement;
    final name = Name.forElement(member);
    if (owner is! InterfaceElement || name == null) return const [];
    return owner.getOverridden(name) ?? const [];
  }

  /// The parameter of [member] that [parameter], at [index] of its own
  /// list, stands for.
  static FormalParameterElement? _counterpartIn(
    ExecutableElement member,
    FormalParameterElement parameter,
    int index,
  ) {
    final candidates = member.formalParameters;
    if (parameter.isNamed) {
      return candidates
          .where(
            (candidate) =>
                candidate.isNamed && candidate.name == parameter.name,
          )
          .firstOrNull;
    }
    if (index >= candidates.length) return null;
    final candidate = candidates[index];
    return candidate.isOptionalPositional ? candidate : null;
  }

  /// Whether the default of [override] differs from the default that
  /// [base] writes, both evaluated.
  static bool _differ(
    FormalParameterElement override,
    FormalParameterElement base,
  ) {
    if (!base.hasDefaultValue) return false;
    final baseValue = base.computeConstantValue();
    if (baseValue == null) return false;
    if (!override.hasDefaultValue) return !baseValue.isNull;
    final overrideValue = override.computeConstantValue();
    return overrideValue != null && !_same(overrideValue, baseValue);
  }

  static bool _same(DartObject one, DartObject other) => one == other;
}

/// Collects every element a name of the nodes it visits refers to.
final class _Referred extends RecursiveAstVisitor<void> {
  _Referred(this._elements);

  final Set<Element> _elements;

  @override
  void visitSimpleIdentifier(SimpleIdentifier node) {
    if (node.element case final element?) _elements.add(element);
    super.visitSimpleIdentifier(node);
  }
}
