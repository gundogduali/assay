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

/// Reports a filter of an iterable by type that cannot leave anything
/// out: `whereType<T>()` on an iterable whose every element is a `T`
/// already, and `nonNulls` on one whose elements cannot be null. It costs
/// a wrapper and a test of every element for nothing, and most often is
/// left over from a time when the elements had a wider type.
///
/// Only the members of the SDK's iterables are judged, not a member of the same
/// name of another class or extension. A test of one value, `value is T`,
/// is the analyzer's own warning `unnecessary_type_check`.
///
/// A violation covers the name of the filter. It has no fix: where the
/// filter is stale it can go, but it may as well mean that the type of
/// the elements is written wider than meant, and only the author knows
/// which.
final class TypeFilterKeepsEverything extends Rule {
  /// Creates the rule.
  const TypeFilterKeepsEverything();

  @override
  String get name => 'type_filter_keeps_everything';

  @override
  Tier get tier => Tier.advisory;

  @override
  RuleScope get scope => RuleScope.dart;

  @override
  Preset get lowestPreset => Preset.recommended;

  @override
  String get message =>
      'Every element already has this type, so this filter leaves nothing '
      'out.';

  @override
  String get howToFix =>
      'Delete the filter, or narrow the type of the elements if it is '
      'written wider than meant.';

  @override
  List<Violation> violationsIn(ResolvedUnit unit, RuleParameters parameters) {
    final names = <SimpleIdentifier>[];
    unit.unit.accept(_KeepingFilters(unit, names));
    return [for (final name in names) violationAt(unit, name)];
  }
}

/// Collects the name of each filter by type that keeps every element.
final class _KeepingFilters extends RecursiveAstVisitor<void> {
  _KeepingFilters(this._unit, this._names);

  final ResolvedUnit _unit;
  final List<SimpleIdentifier> _names;

  @override
  void visitMethodInvocation(MethodInvocation node) {
    final kept = node.typeArgumentTypes;
    if (node.methodName.name == 'whereType' &&
        _isOfCore(node.methodName.element) &&
        kept != null &&
        kept.length == 1) {
      final element = _elementTypeOf(node.realTarget?.staticType);
      if (element != null &&
          _unit.typeSystem.isSubtypeOf(element, kept.single)) {
        _names.add(node.methodName);
      }
    }
    super.visitMethodInvocation(node);
  }

  @override
  void visitPropertyAccess(PropertyAccess node) {
    _judgeNonNulls(node.propertyName, node.realTarget.staticType);
    super.visitPropertyAccess(node);
  }

  @override
  void visitPrefixedIdentifier(PrefixedIdentifier node) {
    _judgeNonNulls(node.identifier, node.prefix.staticType);
    super.visitPrefixedIdentifier(node);
  }

  void _judgeNonNulls(SimpleIdentifier name, DartType? target) {
    if (name.name != 'nonNulls' || !_isOfCore(name.element)) return;
    final element = _elementTypeOf(target);
    if (element != null &&
        _unit.typeSystem.isNonNullable(element) &&
        element is! DynamicType) {
      _names.add(name);
    }
  }

  /// The type of the elements of [type] where it is an iterable.
  DartType? _elementTypeOf(DartType? type) {
    if (type is! InterfaceType) return null;
    return type
        .asInstanceOf(_unit.typeProvider.iterableElement)
        ?.typeArguments
        .single;
  }
}

/// Whether [element] is declared in `dart:core` or `dart:collection`, which
/// declares the extension that `dart:core` gives `nonNulls` by.
bool _isOfCore(Element? element) => switch (element?.library?.uri) {
  Uri(scheme: 'dart', path: 'core' || 'collection') => true,
  _ => false,
};
