import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/visitor.dart';
import 'package:analyzer/dart/element/element.dart';
import 'package:assay/src/configuration/configuration.dart';
import 'package:assay/src/rule_core/resolved_unit.dart';
import 'package:assay/src/rule_core/rule.dart';
import 'package:assay/src/rule_core/rule_parameters.dart';
import 'package:assay/src/rule_core/tier.dart';
import 'package:assay/src/rule_core/violation.dart';
import 'package:assay/src/rules/flutter_types.dart';

/// Reports each setter of a render object that marks the render object to
/// be laid out or painted again without first asking whether the new value
/// differs from the one it has: a widget gives its render object every
/// property on each rebuild, so an unchanged value costs a layout or a
/// paint each time.
///
/// The render object is of a class that extends Flutter's `RenderObject`.
/// A setter of it is looked at when it calls a `markNeeds…` method of the
/// render object itself, such as `markNeedsLayout` or `markNeedsPaint`, and
/// assigns a field of the class. The call is guarded when it stands inside
/// an `if` whose condition reads both the parameter of the setter and a
/// field the setter assigns, or after an `if` statement of the body whose
/// condition reads both and that leaves the setter. A condition on anything
/// else, such as another field, guards nothing. A setter with one unguarded
/// call is reported.
///
/// Each violation covers the name of the setter.
final class RenderObjectSetterWithoutEqualityCheck extends Rule {
  /// Creates the rule.
  const RenderObjectSetterWithoutEqualityCheck();

  @override
  String get name => 'render_object_setter_without_equality_check';

  @override
  Tier get tier => Tier.advisory;

  @override
  RuleScope get scope => RuleScope.flutter;

  @override
  Preset get lowestPreset => Preset.strict;

  @override
  String get message =>
      'This setter of a render object marks it to be laid out or painted '
      'again without asking whether the value changed, so each rebuild with '
      'the same value costs that work.';

  @override
  String get howToFix =>
      'Return at the start of the setter when the new value equals the '
      "field: 'if (value == _field) return;'.";

  @override
  List<Violation> violationsIn(ResolvedUnit unit, RuleParameters parameters) {
    final unguarded = <MethodDeclaration>[];
    unit.unit.accept(_RenderObjectVisitor(unguarded));
    return [for (final setter in unguarded) violationAt(unit, setter.name)];
  }
}

/// Collects, in source order, the setters of render objects that mark the
/// render object without asking whether the value changed.
final class _RenderObjectVisitor extends RecursiveAstVisitor<void> {
  _RenderObjectVisitor(this._unguarded);

  final List<MethodDeclaration> _unguarded;

  @override
  void visitClassDeclaration(ClassDeclaration node) {
    final element = node.declaredFragment?.element;
    if (element == null || !isOrExtendsFlutterClass(element, 'RenderObject')) {
      return;
    }
    for (final member in node.body.members) {
      if (member is MethodDeclaration &&
          member.isSetter &&
          !member.isStatic &&
          _marksUnguarded(member)) {
        _unguarded.add(member);
      }
    }
  }
}

/// Whether [setter] assigns a field and calls a `markNeeds…` method that no
/// comparison of its parameter with such a field guards.
bool _marksUnguarded(MethodDeclaration setter) {
  final parameter = setter.parameters?.parameters.firstOrNull;
  final value = parameter?.declaredFragment?.element;
  if (value == null) return false;
  final parts = _SetterParts();
  setter.body.accept(parts);
  if (parts.assigned.isEmpty) return false;
  bool comparesValue(Expression condition) {
    final reads = _Reads();
    condition.accept(reads);
    return reads.elements.contains(value) &&
        reads.elements.any(parts.assigned.contains);
  }

  return parts.marks.any((mark) => !_isGuarded(mark, comparesValue));
}

/// Whether [mark] stands inside an `if` whose condition [compares], or after
/// an `if` statement of the body of its function that leaves it and whose
/// condition [compares].
bool _isGuarded(AstNode mark, bool Function(Expression) compares) {
  var inner = mark;
  for (var outer = mark.parent; outer != null; outer = outer.parent) {
    if (outer is IfStatement &&
        outer.expression != inner &&
        compares(outer.expression)) {
      return true;
    }
    if (outer is Block && outer.parent is BlockFunctionBody) {
      return outer.statements
          .takeWhile((statement) => statement != inner)
          .any(
            (statement) =>
                statement is IfStatement &&
                _leaves(statement) &&
                compares(statement.expression),
          );
    }
    inner = outer;
  }
  return false;
}

/// Whether the `then` branch of [statement] is a `return`, or a block that
/// ends with one.
bool _leaves(IfStatement statement) => switch (statement.thenStatement) {
  ReturnStatement() => true,
  Block(:final statements) => statements.lastOrNull is ReturnStatement,
  _ => false,
};

/// The fields a setter assigns and its `markNeeds…` calls on the render
/// object itself.
final class _SetterParts extends RecursiveAstVisitor<void> {
  final Set<Element> assigned = {};
  final List<MethodInvocation> marks = [];

  @override
  void visitAssignmentExpression(AssignmentExpression node) {
    final written = node.writeElement?.baseElement;
    final field = switch (written) {
      final FieldElement field => field,
      PropertyAccessorElement(:final FieldElement variable) => variable,
      _ => null,
    };
    if (field != null && !field.isStatic) assigned.add(field);
    super.visitAssignmentExpression(node);
  }

  @override
  void visitMethodInvocation(MethodInvocation node) {
    final target = node.realTarget?.unParenthesized;
    final method = node.methodName.element;
    if ((target == null || target is ThisExpression) &&
        node.methodName.name.startsWith('markNeeds') &&
        method != null &&
        isDeclaredInFlutter(method)) {
      marks.add(node);
    }
    super.visitMethodInvocation(node);
  }

  @override
  void visitFunctionExpression(FunctionExpression node) {}
}

/// The fields and the parameter that an expression reads.
final class _Reads extends RecursiveAstVisitor<void> {
  final Set<Element> elements = {};

  @override
  void visitSimpleIdentifier(SimpleIdentifier node) {
    final element = node.element?.baseElement;
    switch (element) {
      case PropertyAccessorElement(:final FieldElement variable):
        elements.add(variable);
      case final Element element:
        elements.add(element);
      case null:
    }
  }
}
