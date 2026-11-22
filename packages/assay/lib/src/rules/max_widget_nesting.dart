import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/visitor.dart';
import 'package:assay/src/rule_core/resolved_unit.dart';
import 'package:assay/src/rule_core/rule.dart';
import 'package:assay/src/rule_core/rule_parameters.dart';
import 'package:assay/src/rule_core/tier.dart';
import 'package:assay/src/rule_core/violation.dart';
import 'package:assay/src/rules/limits.dart';
import 'package:assay/src/rules/widget_expressions.dart';

/// Reports each widget expression that nests its widgets deeper than the
/// limit.
///
/// A widget expression is a widget constructor call with everything that is
/// written in its arguments. Its depth is the largest number of widget
/// constructor calls that stand one inside the other in it: the outermost
/// widget is at level 1, and a widget constructor call written anywhere in
/// an argument of another is one level below that one.
///
/// Only a widget constructor call is a level. What stands between two of
/// them adds none and is looked through: a collection literal with its `if`,
/// `for` and spread elements, a conditional expression, a call that creates
/// no widget, and a function that returns a widget or a collection of
/// widgets, such as a builder callback. A function that returns anything
/// else, such as the callback of an event, ends the widget expression: a
/// widget created in there starts a widget expression of its own, at level
/// 1. What a called function builds, and what a variable holds, is not part
/// of the widget expression that names it.
///
/// The limit is the rule parameter [max]. The rule gives it no number, a
/// preset does; with no limit the rule reports nothing. A widget expression
/// whose depth equals the limit is no violation.
///
/// A widget expression has at most one violation, which covers the
/// constructor name of its outermost widget.
final class MaxWidgetNesting extends Rule {
  /// Creates the rule.
  const MaxWidgetNesting();

  /// The rule parameter that is the limit: the largest depth a widget
  /// expression may have.
  static const max = LimitRuleParameter(
    name: 'max',
    description:
        'The largest number of widget constructor calls that may stand one '
        'inside the other in a widget expression. The rule gives no number '
        'itself: a preset does.',
  );

  @override
  String get name => 'max_widget_nesting';

  @override
  Tier get tier => Tier.advisory;

  @override
  RuleScope get scope => RuleScope.flutter;

  @override
  String get message =>
      'This widget expression nests its widgets deeper than the limit '
      'allows.';

  @override
  String get howToFix =>
      'Move an inner part of the expression into a widget class of its own '
      'and create that widget here.';

  @override
  RuleParameterSchema get parameterSchema => const RuleParameterSchema([max]);

  @override
  List<Violation> violationsIn(ResolvedUnit unit, RuleParameters parameters) {
    final limit = parameters.valueOf(max);
    final most = limit.max;
    if (most == null) return const [];
    final visitor = _WidgetExpressionVisitor();
    unit.unit.accept(visitor);
    return [
      for (final expression in visitor.expressions)
        if (limit.isPassedBy(expression.depth))
          _violationOf(unit, expression, most),
    ];
  }

  Violation _violationOf(
    ResolvedUnit unit,
    _WidgetExpression expression,
    int most,
  ) {
    final place = violationAt(unit, expression.outermost.constructorName);
    return Violation(
      rule: place.rule,
      file: place.file,
      range: place.range,
      message:
          'This widget expression nests its widgets '
          '${counted(expression.depth, 'level', 'levels')} deep, which is '
          'over the limit of $most.',
      howToFix: place.howToFix,
    );
  }
}

/// One widget expression: its outermost widget constructor call, and its
/// depth.
final class _WidgetExpression {
  _WidgetExpression(this.outermost);

  /// The widget constructor call that no other one of the widget expression
  /// is around.
  final InstanceCreationExpression outermost;

  /// The largest number of widget constructor calls that stand one inside
  /// the other in the widget expression, the outermost one counted.
  int depth = 1;
}

/// Collects the widget expressions of a compilation unit, in source order.
final class _WidgetExpressionVisitor extends RecursiveAstVisitor<void> {
  /// The widget expressions found so far, in the order they start in.
  final List<_WidgetExpression> expressions = [];

  /// The widget expression that the node being visited is in, or `null`
  /// when it is in none.
  _WidgetExpression? _current;

  /// The number of widget constructor calls of [_current] that are around
  /// the node being visited.
  int _level = 0;

  @override
  void visitInstanceCreationExpression(InstanceCreationExpression node) {
    if (widgetClassCreatedBy(node) == null) {
      return super.visitInstanceCreationExpression(node);
    }
    final expression = _current ??= _startAt(node);
    _level++;
    if (_level > expression.depth) expression.depth = _level;
    super.visitInstanceCreationExpression(node);
    _level--;
    if (_level == 0) _current = null;
  }

  @override
  void visitFunctionExpression(FunctionExpression node) {
    if (continuesWidgetExpression(node)) {
      return super.visitFunctionExpression(node);
    }
    final (around, level) = (_current, _level);
    _current = null;
    _level = 0;
    super.visitFunctionExpression(node);
    _current = around;
    _level = level;
  }

  _WidgetExpression _startAt(InstanceCreationExpression node) {
    final expression = _WidgetExpression(node);
    expressions.add(expression);
    return expression;
  }
}
