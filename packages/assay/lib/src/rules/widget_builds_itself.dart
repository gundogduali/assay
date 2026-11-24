import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/token.dart';
import 'package:analyzer/dart/ast/visitor.dart';
import 'package:analyzer/dart/element/element.dart';
import 'package:analyzer/dart/element/type.dart';
import 'package:assay/src/configuration/configuration.dart';
import 'package:assay/src/rule_core/resolved_unit.dart';
import 'package:assay/src/rule_core/rule.dart';
import 'package:assay/src/rule_core/rule_parameters.dart';
import 'package:assay/src/rule_core/tier.dart';
import 'package:assay/src/rule_core/violation.dart';
import 'package:assay/src/rules/flutter_types.dart';
import 'package:assay/src/rules/under_condition.dart';

/// Reports each widget that the `build` of its own class creates whenever
/// it runs: the widget is built again inside itself, without end, until
/// the stack overflows.
///
/// The class is one that extends Flutter's `StatelessWidget`, whose
/// `build` builds the class itself, or Flutter's `State`, whose `build`
/// builds its widget class. A constructor call of exactly that class in
/// the `build` is reported when nothing decides whether it runs: it stands
/// in no function written inside the `build`, such as a builder or the
/// callback of an event, which may run later or never; and under no
/// condition: no `if`, conditional expression, `switch`, loop, `catch`,
/// right operand of `&&`, `||` or `??`, and after no `if` statement that
/// can leave the `build`. A widget that builds a smaller one of itself
/// under such a condition, as a tree does, ends.
///
/// Each violation covers the name of the constructor.
final class WidgetBuildsItself extends Rule {
  /// Creates the rule.
  const WidgetBuildsItself();

  @override
  String get name => 'widget_builds_itself';

  @override
  Tier get tier => Tier.blocking;

  @override
  RuleScope get scope => RuleScope.flutter;

  @override
  Preset get lowestPreset => Preset.recommended;

  @override
  String get message =>
      'The build of this widget creates the widget itself whenever it runs, '
      'so building it never ends and overflows the stack.';

  @override
  String get howToFix =>
      'Build another widget here, or create this one only under a condition '
      'that ends the repetition.';

  @override
  List<Violation> violationsIn(ResolvedUnit unit, RuleParameters parameters) {
    final found = <ConstructorName>[];
    unit.unit.accept(_WidgetClassVisitor(found));
    return [for (final name in found) violationAt(unit, name)];
  }
}

/// Collects, in source order, the constructor calls of each widget class in
/// its own `build` that run whenever the `build` runs.
final class _WidgetClassVisitor extends RecursiveAstVisitor<void> {
  _WidgetClassVisitor(this._found);

  final List<ConstructorName> _found;

  @override
  void visitClassDeclaration(ClassDeclaration node) {
    final element = node.declaredFragment?.element;
    final widget = element == null ? null : _builtClassOf(element);
    if (widget == null) return;
    for (final member in node.body.members) {
      if (member is MethodDeclaration &&
          member.name.lexeme == 'build' &&
          !member.isStatic &&
          !member.isGetter) {
        member.body.accept(_SelfCreationFinder(widget, member, _found));
      }
    }
  }

  /// The widget class that the `build` of [element] builds: [element]
  /// itself for a stateless widget, the widget class of a state; `null`
  /// for any other class.
  static InterfaceElement? _builtClassOf(InterfaceElement element) {
    if (isOrExtendsFlutterClass(element, 'StatelessWidget')) return element;
    if (isOrExtendsFlutterClass(element, 'State')) {
      return widgetOfState(element);
    }
    return null;
  }
}

/// Finds the constructor calls of one widget class in a `build` that run
/// whenever the `build` runs.
final class _SelfCreationFinder extends RecursiveAstVisitor<void> {
  _SelfCreationFinder(this._widget, this._build, this._found);

  final InterfaceElement _widget;
  final MethodDeclaration _build;
  final List<ConstructorName> _found;

  @override
  void visitFunctionExpression(FunctionExpression node) {}

  @override
  void visitInstanceCreationExpression(InstanceCreationExpression node) {
    final type = node.staticType;
    if (type is InterfaceType &&
        type.element == _widget &&
        !isUnderCondition(node) &&
        !_isRepeatedOrGuarded(node)) {
      _found.add(node.constructorName);
    }
    super.visitInstanceCreationExpression(node);
  }

  /// Whether [node] stands in a loop, a `catch` clause or the right operand
  /// of an operator that may not evaluate it, inside the `build`.
  bool _isRepeatedOrGuarded(AstNode node) {
    var inner = node;
    for (
      var outer = node.parent;
      outer != null && outer != _build;
      inner = outer, outer = outer.parent
    ) {
      final guards = switch (outer) {
        ForElement() ||
        ForStatement() ||
        WhileStatement() ||
        DoStatement() ||
        CatchClause() => true,
        BinaryExpression(:final operator, :final rightOperand) =>
          rightOperand == inner && _isShortCircuit(operator.type),
        _ => false,
      };
      if (guards) return true;
    }
    return false;
  }

  static bool _isShortCircuit(TokenType operator) =>
      operator == TokenType.AMPERSAND_AMPERSAND ||
      operator == TokenType.BAR_BAR ||
      operator == TokenType.QUESTION_QUESTION;
}
