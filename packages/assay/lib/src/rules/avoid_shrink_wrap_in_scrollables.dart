import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/visitor.dart';
import 'package:analyzer/dart/element/element.dart';
import 'package:assay/src/rule_core/resolved_unit.dart';
import 'package:assay/src/rule_core/rule.dart';
import 'package:assay/src/rule_core/rule_parameters.dart';
import 'package:assay/src/rule_core/tier.dart';
import 'package:assay/src/rule_core/violation.dart';
import 'package:assay/src/rules/flutter_types.dart';
import 'package:assay/src/rules/widget_expressions.dart';

/// Reports each `shrinkWrap: true` on a scrollable that is inside another
/// scrollable in the same widget expression.
///
/// A scrollable is a widget of one of the classes of the Flutter framework
/// that scroll a content of any length, or of a class that extends one:
/// `ScrollView`, which `ListView`, `GridView` and `CustomScrollView` extend,
/// `SingleChildScrollView`, `AnimatedList`, `AnimatedGrid`,
/// `ReorderableList` and `ReorderableListView`.
///
/// One scrollable is inside another when its constructor call is written
/// anywhere in an argument of the constructor call of the other, in the
/// same widget expression: through other widgets, a collection literal, a
/// conditional expression, and a function that returns a widget or a
/// collection of widgets, such as a builder callback. A function that
/// returns anything else, such as the callback of an event, ends the widget
/// expression: a scrollable created in there is not inside the scrollable
/// around the callback.
///
/// The argument is reported when its value is the literal `true`. Each
/// violation covers the argument, its name and its value.
final class AvoidShrinkWrapInScrollables extends Rule {
  /// Creates the rule.
  const AvoidShrinkWrapInScrollables();

  @override
  String get name => 'avoid_shrink_wrap_in_scrollables';

  @override
  Tier get tier => Tier.advisory;

  @override
  RuleScope get scope => RuleScope.flutter;

  @override
  String get message =>
      'This scrollable is inside another scrollable and shrink-wraps, so '
      'it builds and lays out every one of its children at once, also '
      'those that are off the screen.';

  @override
  String get howToFix =>
      "Make the two one scrollable: a 'CustomScrollView' whose slivers hold "
      'the content of both, or one list that holds every item.';

  @override
  List<Violation> violationsIn(ResolvedUnit unit, RuleParameters parameters) {
    final visitor = _ScrollableVisitor();
    unit.unit.accept(visitor);
    return [
      for (final argument in visitor.shrinkWraps) violationAt(unit, argument),
    ];
  }
}

/// The classes of the Flutter framework whose widgets are scrollables, by
/// themselves and by the classes that extend them.
const _scrollableClasses = [
  'ScrollView',
  'SingleChildScrollView',
  'AnimatedList',
  'AnimatedGrid',
  'ReorderableList',
  'ReorderableListView',
];

/// The name of the argument that makes a scrollable shrink-wrap.
const _shrinkWrap = 'shrinkWrap';

bool _isScrollable(InterfaceElement widget) =>
    _scrollableClasses.any((name) => isOrExtendsFlutterClass(widget, name));

/// Collects, in source order, the `shrinkWrap: true` arguments of the
/// scrollables that are inside another scrollable in their widget
/// expression.
final class _ScrollableVisitor extends RecursiveAstVisitor<void> {
  /// The arguments found so far.
  final List<NamedArgument> shrinkWraps = [];

  /// The number of scrollables of the widget expression being visited that
  /// are around the node being visited.
  int _scrollablesAround = 0;

  @override
  void visitInstanceCreationExpression(InstanceCreationExpression node) {
    final widget = widgetClassCreatedBy(node);
    if (widget == null || !_isScrollable(widget)) {
      return super.visitInstanceCreationExpression(node);
    }
    if (_scrollablesAround > 0) {
      final shrinkWrap = _shrinkWrapTrueOf(node);
      if (shrinkWrap != null) shrinkWraps.add(shrinkWrap);
    }
    _scrollablesAround++;
    super.visitInstanceCreationExpression(node);
    _scrollablesAround--;
  }

  @override
  void visitFunctionExpression(FunctionExpression node) {
    if (continuesWidgetExpression(node)) {
      return super.visitFunctionExpression(node);
    }
    final around = _scrollablesAround;
    _scrollablesAround = 0;
    super.visitFunctionExpression(node);
    _scrollablesAround = around;
  }

  /// The argument of [node] that is `shrinkWrap: true`, or `null` when it
  /// has none.
  static NamedArgument? _shrinkWrapTrueOf(InstanceCreationExpression node) {
    for (final argument in node.argumentList.arguments) {
      if (argument is! NamedArgument) continue;
      if (argument.name.lexeme != _shrinkWrap) continue;
      final value = argument.argumentExpression.unParenthesized;
      if (value is BooleanLiteral && value.value) return argument;
    }
    return null;
  }
}
