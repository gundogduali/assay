import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/visitor.dart';
import 'package:assay/src/rule_core/resolved_unit.dart';
import 'package:assay/src/rule_core/rule.dart';
import 'package:assay/src/rule_core/rule_parameters.dart';
import 'package:assay/src/rule_core/tier.dart';
import 'package:assay/src/rule_core/violation.dart';
import 'package:assay/src/rules/flutter_types.dart';
import 'package:assay/src/rules/widget_arguments.dart';
import 'package:assay/src/rules/widget_expressions.dart';

/// Reports each `Opacity` of Flutter whose child is an `Image` of Flutter:
/// the opacity paints the image into a layer of its own and blends that
/// layer, where the image can paint itself with the opacity at no such
/// cost.
///
/// The child is the value of the `child` argument itself, a constructor
/// call of `Image` by any of its constructors. An `Opacity` whose
/// `opacity` is the literal `0` or `1` is not reported, since Flutter
/// paints no layer for either.
///
/// Each violation covers the name of the constructor of the `Opacity`.
final class OpacityAroundImage extends Rule {
  /// Creates the rule.
  const OpacityAroundImage();

  @override
  String get name => 'opacity_around_image';

  @override
  Tier get tier => Tier.advisory;

  @override
  RuleScope get scope => RuleScope.flutter;

  @override
  String get message =>
      'This Opacity paints its image into a layer of its own to blend it, '
      'which costs far more than the image painting itself with the '
      'opacity.';

  @override
  String get howToFix =>
      "Give the opacity to the image instead: 'opacity: "
      "AlwaysStoppedAnimation(value)', or an animation that changes it.";

  @override
  List<Violation> violationsIn(ResolvedUnit unit, RuleParameters parameters) {
    final found = <ConstructorName>[];
    unit.unit.accept(_OpacityVisitor(found));
    return [for (final name in found) violationAt(unit, name)];
  }
}

/// Collects, in source order, the constructor names of the `Opacity`
/// widgets whose child is an `Image`.
final class _OpacityVisitor extends RecursiveAstVisitor<void> {
  _OpacityVisitor(this._found);

  final List<ConstructorName> _found;

  @override
  void visitInstanceCreationExpression(InstanceCreationExpression node) {
    final widget = widgetClassCreatedBy(node);
    if (widget != null &&
        isFlutterClass(widget, 'Opacity') &&
        _hasImageChild(node.argumentList) &&
        !_paintsNoLayer(node.argumentList)) {
      _found.add(node.constructorName);
    }
    super.visitInstanceCreationExpression(node);
  }

  static bool _hasImageChild(ArgumentList arguments) {
    final child = namedArgumentOf(
      arguments,
      'child',
    )?.argumentExpression.unParenthesized;
    if (child is! InstanceCreationExpression) return false;
    final widget = widgetClassCreatedBy(child);
    return widget != null && isFlutterClass(widget, 'Image');
  }

  /// Whether the `opacity` of [arguments] is the literal `0` or `1`.
  static bool _paintsNoLayer(ArgumentList arguments) {
    final value = namedArgumentOf(
      arguments,
      'opacity',
    )?.argumentExpression.unParenthesized;
    final number = switch (value) {
      IntegerLiteral(:final value) => value?.toDouble(),
      DoubleLiteral(:final value) => value,
      _ => null,
    };
    return number == 0 || number == 1;
  }
}
