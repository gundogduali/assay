import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/visitor.dart';
import 'package:assay/src/configuration/configuration.dart';
import 'package:assay/src/rule_core/resolved_unit.dart';
import 'package:assay/src/rule_core/rule.dart';
import 'package:assay/src/rule_core/rule_parameters.dart';
import 'package:assay/src/rule_core/tier.dart';
import 'package:assay/src/rule_core/violation.dart';
import 'package:assay/src/rules/flutter_types.dart';

/// Reports each use, in a constructor of a Flutter `State`, of what the
/// state has only once it is mounted: its `widget`, its `context` and its
/// `setState`. A state is created before it is mounted, so each of them
/// throws there.
///
/// A use is a read of the `widget` or the `context` getter of Flutter's
/// `State`, or a call or a tear-off of its `setState`, on the state itself:
/// with no target or on `this`. A use of the `context` covers each lookup
/// through it, such as `Theme.of(context)`. A use inside a function
/// written in the constructor is not reported, since the function may run
/// once the state is mounted, and neither is a read of `mounted`, which
/// gives false there and throws nothing. Field setup that uses none of
/// them is fine in a constructor.
///
/// Each violation covers the name that is used.
final class WidgetAccessInStateConstructor extends Rule {
  /// Creates the rule.
  const WidgetAccessInStateConstructor();

  @override
  String get name => 'widget_access_in_state_constructor';

  @override
  Tier get tier => Tier.blocking;

  @override
  RuleScope get scope => RuleScope.flutter;

  @override
  Preset get lowestPreset => Preset.recommended;

  @override
  String get message =>
      "This State constructor uses the state's widget, context or setState, "
      'which the state has only once it is mounted, so it throws.';

  @override
  String get howToFix =>
      "Move this into 'initState', or into 'didChangeDependencies' where it "
      'depends on the context.';

  @override
  List<Violation> violationsIn(ResolvedUnit unit, RuleParameters parameters) {
    final uses = <SimpleIdentifier>[];
    unit.unit.accept(_StateConstructorVisitor(uses));
    return [for (final use in uses) violationAt(unit, use)];
  }
}

/// The members of Flutter's `State` that throw before the state is mounted.
const _mountedOnly = ['widget', 'context', 'setState'];

/// Collects, in source order, the uses of what throws before a state is
/// mounted in the constructors of each class that extends Flutter's `State`.
final class _StateConstructorVisitor extends RecursiveAstVisitor<void> {
  _StateConstructorVisitor(this._uses);

  final List<SimpleIdentifier> _uses;

  @override
  void visitClassDeclaration(ClassDeclaration node) {
    final element = node.declaredFragment?.element;
    if (element == null || !isOrExtendsFlutterClass(element, 'State')) return;
    for (final member in node.body.members) {
      if (member is ConstructorDeclaration && member.factoryKeyword == null) {
        member.accept(_MountedOnlyUseFinder(_uses));
      }
    }
  }
}

/// Finds the uses of what throws before a state is mounted, outside the
/// functions written inside what it visits.
final class _MountedOnlyUseFinder extends RecursiveAstVisitor<void> {
  _MountedOnlyUseFinder(this._uses);

  final List<SimpleIdentifier> _uses;

  @override
  void visitFunctionExpression(FunctionExpression node) {}

  @override
  void visitSimpleIdentifier(SimpleIdentifier node) {
    if (_isOnTheStateItself(node) &&
        _mountedOnly.any(
          (named) => isFlutterMember(node.element, of: 'State', named: named),
        )) {
      _uses.add(node);
    }
  }

  /// Whether [name] is used with no target, or on `this`.
  static bool _isOnTheStateItself(SimpleIdentifier name) =>
      switch (name.parent) {
        PropertyAccess(:final target, :final propertyName)
            when propertyName == name =>
          target?.unParenthesized is ThisExpression,
        MethodInvocation(:final target, :final methodName)
            when methodName == name =>
          target == null || target.unParenthesized is ThisExpression,
        PrefixedIdentifier(:final identifier) when identifier == name => false,
        _ => true,
      };
}
