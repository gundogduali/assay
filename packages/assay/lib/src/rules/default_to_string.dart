import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/visitor.dart';
import 'package:analyzer/dart/element/element.dart';
import 'package:assay/src/rule_core/resolved_unit.dart';
import 'package:assay/src/rule_core/rule.dart';
import 'package:assay/src/rule_core/rule_parameters.dart';
import 'package:assay/src/rule_core/tier.dart';
import 'package:assay/src/rule_core/violation.dart';
import 'package:assay/src/rules/flutter_types.dart';
import 'package:assay/src/rules/value_text.dart';

/// Reports a value made text whose class has no `toString` of its own, so
/// that its text is "Instance of 'Order'":
///
/// - a call of `toString()` on it, `order.toString()`;
/// - an interpolation of it in the text of a `Text` widget of Flutter,
///   `Text('$order')`, which shows that text to the user;
/// - an interpolation of it in a `toString`, `'Cart($order)'`, which hands
///   the default text on to whoever prints the outer object.
///
/// The class is one that is neither abstract nor sealed, and neither it nor
/// a class or a mixin above it declares a `toString`; an abstract class may
/// stand for a subclass that declares one. An enum, a record, a function,
/// a type parameter and `Object` itself are not reported. An interpolation
/// anywhere else is not reported, since there the default text is often
/// enough. A violation covers the value or the call.
final class DefaultToString extends Rule {
  /// Creates the rule.
  const DefaultToString();

  @override
  String get name => 'default_to_string';

  @override
  Tier get tier => Tier.advisory;

  @override
  RuleScope get scope => RuleScope.dart;

  @override
  String get message =>
      "This value's class declares no toString, so its text is "
      "\"Instance of 'Name'\" and says nothing of the value.";

  @override
  String get howToFix =>
      'Declare a toString in the class, or make the text from the fields '
      'that matter here.';

  @override
  List<Violation> violationsIn(ResolvedUnit unit, RuleParameters parameters) {
    final found = <Expression>[];
    unit.unit.accept(_DefaultTexts(found, unit));
    return [for (final expression in found) violationAt(unit, expression)];
  }
}

/// Whether the rule reports the interpolation [node] of [unit]: a value
/// with the default text inside the text of a `Text` widget or a
/// `toString`.
bool interpolatesDefaultText(InterpolationExpression node, ResolvedUnit unit) =>
    _hasDefaultText(node.expression, unit) &&
    (isInToString(node) || _isInTextWidget(node));

/// Whether [node] calls `toString()` on a value with the default text.
bool callsDefaultToString(MethodInvocation node, ResolvedUnit unit) {
  final target = node.realTarget;
  return node.methodName.name == 'toString' &&
      node.argumentList.arguments.isEmpty &&
      target != null &&
      target is! ThisExpression &&
      _hasDefaultText(target, unit);
}

/// Whether [value], or what it is but for `null`, has the default text.
bool _hasDefaultText(Expression value, ResolvedUnit unit) {
  final type = value.staticType;
  if (type == null) return false;
  final nonNull = unit.typeSystem.promoteToNonNull(type);
  return showsDefaultText(nonNull, unit.libraryElement);
}

/// Whether [node] is inside the first argument of the constructor of the
/// `Text` widget of Flutter.
bool _isInTextWidget(AstNode node) {
  final text = node.thisOrAncestorMatching(
    (ancestor) =>
        ancestor is ArgumentList &&
        ancestor.parent is InstanceCreationExpression,
  );
  final creation = text?.parent;
  if (text is! ArgumentList || creation is! InstanceCreationExpression) {
    return false;
  }
  final created = creation.constructorName.type.element;
  return created is InterfaceElement &&
      created.name == 'Text' &&
      isDeclaredInFlutter(created) &&
      identical(text.arguments.firstOrNull, _argumentOf(node, text));
}

/// The argument of [arguments] that holds [node].
AstNode? _argumentOf(AstNode node, ArgumentList arguments) {
  AstNode? child = node;
  while (child != null && child.parent != arguments) {
    child = child.parent;
  }
  return child;
}

/// Collects each value with the default text made text where the rule
/// looks.
final class _DefaultTexts extends RecursiveAstVisitor<void> {
  _DefaultTexts(this._found, this._unit);

  final List<Expression> _found;
  final ResolvedUnit _unit;

  @override
  void visitInterpolationExpression(InterpolationExpression node) {
    if (interpolatesDefaultText(node, _unit)) _found.add(node.expression);
    super.visitInterpolationExpression(node);
  }

  @override
  void visitMethodInvocation(MethodInvocation node) {
    if (callsDefaultToString(node, _unit)) _found.add(node);
    super.visitMethodInvocation(node);
  }
}
