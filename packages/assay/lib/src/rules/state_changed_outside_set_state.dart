import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/element/element.dart';
import 'package:assay/src/configuration/configuration.dart' show Preset;
import 'package:assay/src/rule_core/resolved_unit.dart';
import 'package:assay/src/rule_core/rule.dart';
import 'package:assay/src/rule_core/rule_parameters.dart';
import 'package:assay/src/rule_core/tier.dart';
import 'package:assay/src/rule_core/violation.dart';
import 'package:assay/src/rules/setstate_calls.dart';

/// Reports a `setState` of Flutter's `State` with an empty callback right
/// after a statement that changes a field of the state:
/// `_count++; setState(() {});`, where `setState(() => _count++)` says
/// which change the rebuild is for.
///
/// `setState` runs its callback at once and then marks the widget to be
/// built again; the change belongs in the callback, where the reader of
/// the call sees what changed, and where it is made while the state is
/// known to be in the tree.
///
/// Reported only where the statement right before the call, in the same
/// block, assigns to a field of the object, increments it or decrements
/// it, also through an index or a member of it (`_items[i] = item`,
/// `_form.name = name`); a call guarded by an `if` with no `else`, such
/// as `if (mounted)`, counts as the call. An empty `setState` with no such
/// change before it, as in a listener that rebuilds for a change made
/// elsewhere (`controller.addListener(() => setState(() {}))`), has
/// nothing to move into its callback and is not reported. A callback
/// that holds only comments is empty.
///
/// A violation covers the call. There is no fix: a change that awaits a
/// value cannot move into the callback as it is.
final class StateChangedOutsideSetState extends Rule {
  /// Creates the rule.
  const StateChangedOutsideSetState();

  @override
  String get name => 'state_changed_outside_set_state';

  @override
  Tier get tier => Tier.advisory;

  @override
  RuleScope get scope => RuleScope.flutter;

  @override
  Preset get lowestPreset => Preset.strict;

  @override
  String get message =>
      'The state changes before this setState, whose callback is empty, so '
      'the call does not say what changed.';

  @override
  String get howToFix =>
      'Make the change inside the callback of setState, and await what it '
      'needs before the call.';

  @override
  List<Violation> violationsIn(ResolvedUnit unit, RuleParameters parameters) {
    final calls = <MethodInvocation>{};
    unit.unit.accept(SetStateCallCollector(calls));
    final reported = calls.where(_followsChange).toList()
      ..sort((a, b) => a.offset.compareTo(b.offset));
    return [for (final call in reported) violationAt(unit, call)];
  }
}

/// Whether [call] is a `setState` with an empty callback that stands right
/// after a statement that changes a field of the object.
bool _followsChange(MethodInvocation call) {
  final arguments = call.argumentList.arguments;
  if (arguments.length != 1 || !_isEmptyCallback(arguments.single)) {
    return false;
  }
  final statement = _statementOf(call);
  final block = statement?.parent;
  if (statement == null || block is! Block) return false;
  final index = block.statements.indexOf(statement);
  return index > 0 && _changesField(block.statements[index - 1]);
}

/// Whether [argument] is a function literal with an empty block.
bool _isEmptyCallback(Argument argument) => switch (argument) {
  FunctionExpression(body: BlockFunctionBody(:final block)) =>
    block.statements.isEmpty,
  _ => false,
};

/// The statement that [call] makes: the statement of the call itself, or
/// the `if` without `else` that guards it alone; `null` where the call is
/// a part of a larger statement.
Statement? _statementOf(MethodInvocation call) {
  final own = call.parent;
  if (own is! ExpressionStatement) return null;
  final holder = switch (own.parent) {
    Block(statements: [_], parent: final IfStatement guard) => guard,
    final IfStatement guard => guard,
    _ => own,
  };
  return holder is IfStatement &&
          (holder.elseStatement != null || holder.caseClause != null)
      ? null
      : holder;
}

/// Whether [statement] assigns to, increments or decrements a field of
/// the object, or something it reaches through one.
bool _changesField(Statement statement) {
  if (statement is! ExpressionStatement) return false;
  return switch (statement.expression) {
    AssignmentExpression(:final leftHandSide, :final writeElement) =>
      _reachesField(leftHandSide, writeElement),
    PrefixExpression(:final operand, :final writeElement, :final operator)
        when operator.type.isIncrementOperator =>
      _reachesField(operand, writeElement),
    PostfixExpression(:final operand, :final writeElement, :final operator)
        when operator.type.isIncrementOperator =>
      _reachesField(operand, writeElement),
    _ => false,
  };
}

/// Whether [target], written through [written], is a field of the object
/// or reached through one.
bool _reachesField(Expression target, Element? written) {
  if (target is SimpleIdentifier) return _isOwnMember(written);
  var root = target;
  while (true) {
    switch (root) {
      case PropertyAccess(:final target?) || IndexExpression(:final target?):
        root = target;
      case PrefixedIdentifier(:final prefix):
        root = prefix;
      default:
        return root is ThisExpression ||
            (root is SimpleIdentifier && _isOwnMember(root.element));
    }
  }
}

/// Whether [element] is a member of an instance of a class: a field, or
/// the getter or setter of one.
bool _isOwnMember(Element? element) =>
    element is PropertyAccessorElement &&
    !element.isStatic &&
    element.enclosingElement is InterfaceElement;
