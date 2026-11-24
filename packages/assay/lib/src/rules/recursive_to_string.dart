import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/visitor.dart';
import 'package:analyzer/dart/element/element.dart';
import 'package:analyzer/dart/element/type.dart';
import 'package:assay/src/configuration/configuration.dart';
import 'package:assay/src/rule_core/resolved_unit.dart';
import 'package:assay/src/rule_core/rule.dart';
import 'package:assay/src/rule_core/rule_parameters.dart';
import 'package:assay/src/rule_core/tier.dart';
import 'package:assay/src/rule_core/violation.dart';

/// Reports each place where the `toString` of a class, a mixin or an enum
/// makes text of the object itself: `'Point($this)'`, `this.toString()`, a
/// `toString()` without a receiver, or `buffer.write(this)`. Each of them
/// calls the same `toString` again, which never ends and overflows the
/// stack the first time the object is printed.
///
/// A closure in the body is not looked into, since it may run where the
/// object is made text otherwise, and neither is `super.toString()`, which
/// is the inherited text. The `toString` of an extension or an extension
/// type is not reported: `this` there is made text by the `toString` of the
/// value it extends. A violation covers the expression that makes text of
/// the object.
final class RecursiveToString extends Rule {
  /// Creates the rule.
  const RecursiveToString();

  @override
  String get name => 'recursive_to_string';

  @override
  Tier get tier => Tier.blocking;

  @override
  RuleScope get scope => RuleScope.dart;

  @override
  Preset get lowestPreset => Preset.recommended;

  @override
  String get message =>
      'This toString makes text of the object itself, which calls the same '
      'toString again without end and overflows the stack.';

  @override
  String get howToFix =>
      "Build the text from the object's fields, or call super.toString() "
      'for the inherited text.';

  @override
  List<Violation> violationsIn(ResolvedUnit unit, RuleParameters parameters) {
    final found = <Expression>[];
    unit.unit.accept(_ToStringFinder(found));
    return [for (final expression in found) violationAt(unit, expression)];
  }
}

/// Finds each `toString` of a class, a mixin or an enum and collects what
/// in its body makes text of the object itself.
final class _ToStringFinder extends RecursiveAstVisitor<void> {
  _ToStringFinder(this._found);

  final List<Expression> _found;

  @override
  void visitMethodDeclaration(MethodDeclaration node) {
    final element = node.declaredFragment?.element;
    if (node.name.lexeme == 'toString' &&
        element is MethodElement &&
        !element.isStatic &&
        _hasOwnText(element.enclosingElement)) {
      node.body.accept(_SelfText(_found, element));
    }
    super.visitMethodDeclaration(node);
  }

  /// Whether `this` in a member of [owner] is made text by the member's
  /// own `toString`: [owner] is a class, a mixin or an enum.
  static bool _hasOwnText(Element? owner) =>
      owner is ClassElement || owner is MixinElement || owner is EnumElement;
}

/// Collects what makes text of `this` in the body of the `toString` that is
/// [_method], outside closures.
final class _SelfText extends RecursiveAstVisitor<void> {
  _SelfText(this._found, this._method);

  final List<Expression> _found;
  final MethodElement _method;

  @override
  void visitFunctionExpression(FunctionExpression node) {}

  @override
  void visitInterpolationExpression(InterpolationExpression node) {
    if (node.expression.unParenthesized is ThisExpression) {
      _found.add(node.expression);
    }
    super.visitInterpolationExpression(node);
  }

  @override
  void visitMethodInvocation(MethodInvocation node) {
    if (_callsItself(node) || _writesThis(node)) _found.add(node);
    super.visitMethodInvocation(node);
  }

  /// Whether [node] calls [_method] on `this`, with the receiver written or
  /// not.
  bool _callsItself(MethodInvocation node) {
    final target = node.target?.unParenthesized;
    return node.methodName.name == 'toString' &&
        (target == null || target is ThisExpression) &&
        node.methodName.element?.baseElement == _method.baseElement;
  }

  /// Whether [node] writes `this` to a string buffer or another sink of
  /// text, which makes text of it with its `toString`.
  static bool _writesThis(MethodInvocation node) {
    final arguments = node.argumentList.arguments;
    final receiver = node.realTarget?.staticType;
    return const {'write', 'writeln'}.contains(node.methodName.name) &&
        arguments.length == 1 &&
        arguments.single.argumentExpression.unParenthesized is ThisExpression &&
        receiver is InterfaceType &&
        _isSink(receiver);
  }

  /// Whether [type] is the `StringSink` of `dart:core` or a subtype of it.
  static bool _isSink(InterfaceType type) =>
      _isStringSink(type) || type.element.allSupertypes.any(_isStringSink);

  static bool _isStringSink(InterfaceType type) =>
      type.element.name == 'StringSink' && type.element.library.isDartCore;
}
