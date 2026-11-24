import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/visitor.dart';
import 'package:analyzer/dart/element/element.dart';
import 'package:analyzer/dart/element/type.dart';
import 'package:assay/src/rule_core/resolved_unit.dart';
import 'package:assay/src/rule_core/rule.dart';
import 'package:assay/src/rule_core/rule_parameters.dart';
import 'package:assay/src/rule_core/tier.dart';
import 'package:assay/src/rule_core/violation.dart';
import 'package:assay/src/rules/flutter_types.dart';
import 'package:assay/src/rules/name_chain.dart';
import 'package:assay/src/rules/owned_resources.dart';
import 'package:assay/src/rules/resource_types.dart';

/// Reports each listener that a Flutter `State` adds to an object it does
/// not own and never removes: the object outlives the state and goes on
/// calling it after it is disposed.
///
/// An addition is an `addListener` call on a `Listenable` of Flutter, also
/// in a cascade or with `?.`, anywhere in the class. Its target is a chain
/// of names, such as `widget.controller` or `Settings.instance`; an
/// addition on what a call gives, or on a local variable or a parameter,
/// is not followed.
///
/// The state owns the target, and the rule leaves it alone, when the target
/// is a field to which the class assigns an object it creates right there,
/// or a field the class releases: once the state is gone, so is the object
/// with its listeners, and `dispose_owned_resources` reports one that is
/// never released.
///
/// The listener is removed when a `removeListener` call in the class takes
/// the same callback, named the same way, on the same target, or on a
/// target that is no such chain, such as the `oldWidget` of
/// `didUpdateWidget` or a parameter of a helper. A function literal given
/// to `addListener` can never be removed, since no other expression is the
/// same function, and is reported on a target the state does not own. A
/// callback that a call gives is not followed.
///
/// Each violation covers the `addListener` call.
final class ListenerNeverRemoved extends Rule {
  /// Creates the rule.
  const ListenerNeverRemoved();

  @override
  String get name => 'listener_never_removed';

  @override
  Tier get tier => Tier.advisory;

  @override
  RuleScope get scope => RuleScope.flutter;

  @override
  String get message =>
      'This State adds a listener to an object it does not own and never '
      'removes it, so the object goes on calling the State after it is '
      'disposed.';

  @override
  String get howToFix =>
      "Remove the listener in 'dispose' with the same callback, kept in a "
      'method or a field rather than written as a function literal.';

  @override
  List<Violation> violationsIn(ResolvedUnit unit, RuleParameters parameters) {
    final kept = <MethodInvocation>[];
    unit.unit.accept(_StateClassVisitor(kept));
    return [for (final addition in kept) violationAt(unit, addition)];
  }
}

/// Collects, in source order, the listener additions that a class that
/// extends Flutter's `State` never undoes.
final class _StateClassVisitor extends RecursiveAstVisitor<void> {
  _StateClassVisitor(this._kept);

  final List<MethodInvocation> _kept;

  @override
  void visitClassDeclaration(ClassDeclaration node) {
    final element = node.declaredFragment?.element;
    if (element == null || !isOrExtendsFlutterClass(element, 'State')) return;
    final calls = _ListenerCalls();
    node.accept(calls);
    final owned = _OwnedFields();
    node.accept(owned);
    for (final addition in calls.additions) {
      final target = addition.target;
      if (owned.fields.contains(_fieldNamedBy(target.first))) continue;
      final callback = addition.callback;
      if (callback == null ||
          !calls.removals.any((removal) => removal.undoes(target, callback))) {
        _kept.add(addition.call);
      }
    }
  }
}

/// The field that [element], the first name of a chain, reads: itself, or
/// the field of its getter.
Element? _fieldNamedBy(Element element) => switch (element.baseElement) {
  PropertyAccessorElement(:final FieldElement variable) => variable,
  final other => other,
};

/// One `addListener` call: its target, a chain of names, and its
/// callback, if it is one; `null` for a function literal.
typedef _Addition = ({
  MethodInvocation call,
  NameChain target,
  NameChain? callback,
});

/// One `removeListener` call: its target and its callback, each if it is a
/// chain of names.
final class _ListenerCall {
  _ListenerCall(this._target, this.callback);

  final NameChain? _target;
  final NameChain? callback;

  /// Whether this removal undoes the addition of [callback] to [target].
  bool undoes(NameChain target, NameChain callback) {
    final removed = this.callback;
    if (removed == null || !removed.isSameAs(callback)) return false;
    final from = _target;
    return from == null || from.isSameAs(target) || !_isOfTheClass(from);
  }

  /// Whether [chain] starts at a member of the class or a declaration
  /// outside it, and not at a local variable or a parameter.
  static bool _isOfTheClass(NameChain chain) => switch (chain.first) {
    LocalVariableElement() || FormalParameterElement() => false,
    _ => true,
  };
}

/// Collects the `addListener` and `removeListener` calls of a class on a
/// `Listenable` of Flutter.
final class _ListenerCalls extends RecursiveAstVisitor<void> {
  final List<_Addition> additions = [];
  final List<_ListenerCall> removals = [];

  @override
  void visitMethodInvocation(MethodInvocation node) {
    super.visitMethodInvocation(node);
    final name = node.methodName.name;
    final target = node.realTarget;
    final value = _callbackOf(node);
    if (target == null || value == null || !_isListenable(target)) return;
    final callback = NameChain.of(value);
    final chain = NameChain.of(target);
    if (name == 'removeListener') {
      removals.add(_ListenerCall(chain, callback));
    } else if (name == 'addListener' &&
        chain != null &&
        _ListenerCall._isOfTheClass(chain) &&
        (callback != null || value is FunctionExpression)) {
      additions.add((call: node, target: chain, callback: callback));
    }
  }

  /// The callback that [node] is given as its one positional argument.
  static Expression? _callbackOf(MethodInvocation node) =>
      switch (node.argumentList.arguments.firstOrNull) {
        NamedArgument() || null => null,
        final argument => argument.argumentExpression.unParenthesized,
      };

  static bool _isListenable(Expression target) {
    final type = target.staticType;
    return type is InterfaceType &&
        isOrExtendsFlutterClass(type.element, 'Listenable');
  }
}

/// Collects the fields of a class that it owns: those to which it assigns
/// an object it creates right there, and those it releases.
final class _OwnedFields extends RecursiveAstVisitor<void> {
  final Set<Element> fields = {};

  @override
  void visitVariableDeclaration(VariableDeclaration node) {
    final value = node.initializer;
    final field = node.declaredFragment?.element;
    if (field is FieldElement && value != null && mayCreate(value)) {
      fields.add(field);
    }
    super.visitVariableDeclaration(node);
  }

  @override
  void visitConstructorFieldInitializer(ConstructorFieldInitializer node) {
    final field = node.fieldName.element?.baseElement;
    if (field != null && mayCreate(node.expression)) fields.add(field);
    super.visitConstructorFieldInitializer(node);
  }

  @override
  void visitAssignmentExpression(AssignmentExpression node) {
    final field = switch (node.writeElement?.baseElement) {
      final FieldElement field => field,
      PropertyAccessorElement(:final FieldElement variable) => variable,
      _ => null,
    };
    if (field != null && mayCreate(node.rightHandSide)) fields.add(field);
    super.visitAssignmentExpression(node);
  }

  @override
  void visitMethodInvocation(MethodInvocation node) {
    final field = fieldOf(node.realTarget);
    if (field != null && ResourceTypes.saysRelease(node.methodName.name)) {
      fields.add(field);
    }
    super.visitMethodInvocation(node);
  }
}
