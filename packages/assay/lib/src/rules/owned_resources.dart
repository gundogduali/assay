/// The resources of a Flutter `State`: which of its fields it creates and
/// which of them its `dispose` releases.
library;

import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/token.dart';
import 'package:analyzer/dart/ast/visitor.dart';
import 'package:analyzer/dart/element/element.dart';
import 'package:assay/src/rules/flutter_types.dart';
import 'package:assay/src/rules/resource_types.dart';

/// The fields of the class [node] that are resources the class creates and
/// never releases, in source order: empty when [node] extends no `State` of
/// Flutter.
///
/// A resource is a field of an instance whose type [types] says has to be
/// released. The class creates it when a resource created right there is
/// assigned to it anywhere in the class, see [OwnedResource.isCreated]. It
/// releases it when the `dispose` of the class, or a method of the class
/// that `dispose` calls, calls a method on it that releases it, on it or on
/// its `sink`, or hands it on.
List<OwnedResource> unreleasedResourcesOf(
  ClassDeclaration node,
  ResourceTypes types,
) {
  final element = node.declaredFragment?.element;
  if (element == null || !isOrExtendsFlutterClass(element, _stateClass)) {
    return const [];
  }
  final resources = _resourcesOf(node, types);
  if (resources.isEmpty) return const [];

  node.accept(_CreationFinder(resources));
  final releases = _ReleaseFinder(resources);
  for (final method in _reachableFromDispose(node)) {
    method.body.accept(releases);
  }
  return [
    for (final resource in resources.values)
      if (resource.isCreated && !resource._isReleased) resource,
  ];
}

/// The fields of the class [node] that are resources: the fields of an
/// instance whose type has to be released.
Map<FieldElement, OwnedResource> _resourcesOf(
  ClassDeclaration node,
  ResourceTypes types,
) {
  final resources = <FieldElement, OwnedResource>{};
  for (final member in node.body.members) {
    if (member is! FieldDeclaration || member.isStatic) continue;
    for (final variable in member.fields.variables) {
      final field = variable.declaredFragment?.element;
      if (field is! FieldElement) continue;
      final releaseMethods = types.releaseMethodsOf(field.type);
      if (releaseMethods.isEmpty) continue;
      resources[field] = OwnedResource._(variable, field, releaseMethods);
    }
  }
  return resources;
}

/// The `dispose` method of the class [node], with every method of the
/// class that it calls on the state itself, directly or through another
/// one of them. Empty when the class declares no `dispose`.
List<MethodDeclaration> _reachableFromDispose(ClassDeclaration node) {
  final methods = <Element, MethodDeclaration>{
    for (final member in node.body.members)
      if (member is MethodDeclaration && !member.isStatic)
        ?member.declaredFragment?.element: member,
  };
  final reached = <MethodDeclaration>{
    for (final method in methods.values)
      if (isDisposeMethod(method)) method,
  };
  final pending = reached.toList();
  while (pending.isNotEmpty) {
    final calls = _OwnCallCollector(methods);
    pending.removeLast().body.accept(calls);
    for (final called in calls.called) {
      if (reached.add(called)) pending.add(called);
    }
  }
  return reached.toList();
}

/// Whether [member] is the method of an instance named `dispose`, and no
/// getter or setter of that name.
bool isDisposeMethod(ClassMember member) =>
    member is MethodDeclaration &&
    member.name.lexeme == disposeName &&
    !member.isStatic &&
    !member.isGetter &&
    !member.isSetter;

/// The name of the method of a `State` that releases what it holds.
const disposeName = 'dispose';

const _stateClass = 'State';

/// A value that the class assigns to the field of a resource, with the
/// operator of the assignment: `=` for the initializer of the field and for
/// an initializer of a constructor.
typedef AssignedValue = ({Expression value, TokenType operator});

/// One field of a `State` that is a resource.
final class OwnedResource {
  OwnedResource._(this.declaration, this.field, this.releaseMethods);

  /// Where the field is declared.
  final VariableDeclaration declaration;

  /// The field.
  final FieldElement field;

  /// The names of the methods that release it by its type.
  final Set<String> releaseMethods;

  /// Every value that the class assigns to the field, in source order: in
  /// the declaration of the field, in an initializer of a constructor and
  /// in an assignment anywhere in the class.
  final List<AssignedValue> assignments = [];

  /// Whether a call of a method named [name] on the field releases it: the
  /// method is one that releases its type, or its name says release. Which
  /// method the name stands for is not looked at; it may be one of a
  /// subtype or of an extension.
  bool isReleasedBy(String name) =>
      releaseMethods.contains(name) || ResourceTypes.saysRelease(name);

  /// Whether the class assigns a resource it creates to the field: one of
  /// [assignments] is a resource that is created right there, see
  /// [mayCreate].
  bool get isCreated =>
      assignments.any((assigned) => mayCreate(assigned.value));

  /// Whether the class releases the field, or hands it on, where it is
  /// disposed.
  bool _isReleased = false;

  /// Whether `dispose`, or a method of the class that it calls, may release
  /// the field in a form the rule does not follow: it calls an extension
  /// method on the field, which may wrap the release under a name that
  /// does not say so, or reads the field under a cast, as in
  /// `(controller as ChangeNotifier).dispose()`. A second release call
  /// could then release the resource twice.
  bool get mayBeReleasedUnseen => _mayBeReleasedUnseen;
  bool _mayBeReleasedUnseen = false;
}

/// Whether [value] is, or can be, a resource that is created right there:
/// a constructor call, also one written as a dot shorthand, the `listen`
/// call that gives a subscription, a cascade on one of them, or a `??` or
/// a conditional expression with one of them among its operands.
bool mayCreate(Expression value) => switch (value.unParenthesized) {
  InstanceCreationExpression() || DotShorthandConstructorInvocation() => true,
  MethodInvocation(:final methodName, :final staticType) =>
    methodName.name == _listen && ResourceTypes.isSubscription(staticType),
  CascadeExpression(:final target) => mayCreate(target),
  AsExpression(:final expression) => mayCreate(expression),
  ConditionalExpression(:final thenExpression, :final elseExpression) =>
    mayCreate(thenExpression) || mayCreate(elseExpression),
  BinaryExpression(:final leftOperand, :final operator, :final rightOperand)
      when operator.type == TokenType.QUESTION_QUESTION =>
    mayCreate(leftOperand) || mayCreate(rightOperand),
  _ => false,
};

/// Whether [value] is a resource that is created right there whenever it
/// is evaluated: a constructor call, also one written as a dot shorthand,
/// the `listen` call that gives a subscription, a cascade on one of them,
/// or a conditional expression of which both branches are one. A `??` is
/// not: its left operand is not created there.
bool createsForCertain(Expression value) => switch (value.unParenthesized) {
  InstanceCreationExpression() || DotShorthandConstructorInvocation() => true,
  MethodInvocation(:final methodName, :final staticType) =>
    methodName.name == _listen && ResourceTypes.isSubscription(staticType),
  CascadeExpression(:final target) => createsForCertain(target),
  AsExpression(:final expression) => createsForCertain(expression),
  ConditionalExpression(:final thenExpression, :final elseExpression) =>
    createsForCertain(thenExpression) && createsForCertain(elseExpression),
  _ => false,
};

const _listen = 'listen';

/// The field that [expression] reads or names: a bare name, or a name on
/// `this`, with or without parentheses and a null assertion. `null` when
/// the expression is anything else.
FieldElement? _fieldOf(Expression? expression) {
  final Element? element;
  switch (expression?.unParenthesized) {
    case SimpleIdentifier(element: final named):
      element = named;
    case PropertyAccess(:final target?, :final propertyName)
        when target.unParenthesized is ThisExpression:
      element = propertyName.element;
    case PostfixExpression(:final operand, :final operator)
        when operator.type == TokenType.BANG:
      return _fieldOf(operand);
    default:
      return null;
  }
  return switch (element?.baseElement) {
    final FieldElement field => field,
    PropertyAccessorElement(:final FieldElement variable) => variable,
    _ => null,
  };
}

/// Records, for each resource, every value the class assigns to its field:
/// in the declaration of the field, in an initializer of a constructor and
/// in an assignment anywhere in the class.
final class _CreationFinder extends RecursiveAstVisitor<void> {
  _CreationFinder(this._resources);

  final Map<FieldElement, OwnedResource> _resources;

  @override
  void visitVariableDeclaration(VariableDeclaration node) {
    final field = node.declaredFragment?.element;
    _assigned(field is FieldElement ? field : null, node.initializer);
    super.visitVariableDeclaration(node);
  }

  @override
  void visitConstructorFieldInitializer(ConstructorFieldInitializer node) {
    final field = node.fieldName.element;
    _assigned(field is FieldElement ? field : null, node.expression);
    super.visitConstructorFieldInitializer(node);
  }

  @override
  void visitAssignmentExpression(AssignmentExpression node) {
    final written = node.writeElement?.baseElement;
    _assigned(
      switch (written) {
        final FieldElement field => field,
        PropertyAccessorElement(:final FieldElement variable) => variable,
        _ => null,
      },
      node.rightHandSide,
      operator: node.operator.type,
    );
    super.visitAssignmentExpression(node);
  }

  void _assigned(
    FieldElement? field,
    Expression? value, {
    TokenType operator = TokenType.EQ,
  }) {
    if (value != null) {
      _resources[field]?.assignments.add((value: value, operator: operator));
    }
  }
}

/// Collects the methods of a class that a body calls on the state itself:
/// with no target, or on `this`.
final class _OwnCallCollector extends RecursiveAstVisitor<void> {
  _OwnCallCollector(this._methods);

  /// The methods the class declares, by their elements.
  final Map<Element, MethodDeclaration> _methods;

  /// The methods that are called.
  final Set<MethodDeclaration> called = {};

  @override
  void visitMethodInvocation(MethodInvocation node) {
    super.visitMethodInvocation(node);
    final target = node.realTarget?.unParenthesized;
    if (target != null && target is! ThisExpression) return;
    final method = _methods[node.methodName.element?.baseElement];
    if (method != null) called.add(method);
  }
}

/// Marks each resource that a body releases or hands on.
///
/// The body releases a resource when it calls a method that releases it on
/// the field, also with `?.`, with `!` or in a cascade, or tears that
/// method off: the release method of its type, or any method whose name
/// says release. The same call on the `sink` of the field releases it too.
/// It hands a resource on when the field is an argument of a
/// call, an element of a list or a set, the value a local variable starts
/// with, or the value an if-case matches: what happens to the resource then
/// is not followed, and the resource counts as released.
final class _ReleaseFinder extends RecursiveAstVisitor<void> {
  _ReleaseFinder(this._resources);

  final Map<FieldElement, OwnedResource> _resources;

  @override
  void visitMethodInvocation(MethodInvocation node) {
    _releasedBy(node.realTarget, node.methodName);
    super.visitMethodInvocation(node);
  }

  @override
  void visitPrefixedIdentifier(PrefixedIdentifier node) {
    _releasedBy(node.prefix, node.identifier);
    super.visitPrefixedIdentifier(node);
  }

  @override
  void visitPropertyAccess(PropertyAccess node) {
    _releasedBy(node.realTarget, node.propertyName);
    super.visitPropertyAccess(node);
  }

  @override
  void visitArgumentList(ArgumentList node) {
    for (final argument in node.arguments) {
      _handedOn(argument.argumentExpression);
    }
    super.visitArgumentList(node);
  }

  @override
  void visitListLiteral(ListLiteral node) {
    node.elements.whereType<Expression>().forEach(_handedOn);
    super.visitListLiteral(node);
  }

  @override
  void visitSetOrMapLiteral(SetOrMapLiteral node) {
    node.elements.whereType<Expression>().forEach(_handedOn);
    super.visitSetOrMapLiteral(node);
  }

  @override
  void visitVariableDeclaration(VariableDeclaration node) {
    _handedOn(node.initializer);
    super.visitVariableDeclaration(node);
  }

  @override
  void visitIfStatement(IfStatement node) {
    if (node.caseClause != null) _handedOn(node.expression);
    super.visitIfStatement(node);
  }

  /// Notes that the member named [member] is called on, or torn off from,
  /// [target]: a resource, or the sink of one.
  void _releasedBy(Expression? target, SimpleIdentifier member) {
    final resource =
        _resources[_fieldOf(target)] ?? _resources[_fieldOf(_ofSink(target))];
    if (resource == null) return;
    if (resource.isReleasedBy(member.name)) resource._isReleased = true;
    if (member.element?.enclosingElement is ExtensionElement) {
      resource._mayBeReleasedUnseen = true;
    }
  }

  @override
  void visitAsExpression(AsExpression node) {
    _resources[_fieldOf(node.expression)]?._mayBeReleasedUnseen = true;
    super.visitAsExpression(node);
  }

  /// What [target] reads the `sink` of, as in `changes.sink`: a stream
  /// controller is closed by closing its sink. `null` when [target] reads
  /// no `sink`.
  static Expression? _ofSink(Expression? target) =>
      switch (target?.unParenthesized) {
        PrefixedIdentifier(:final prefix, :final identifier)
            when identifier.name == _sink =>
          prefix,
        PropertyAccess(:final realTarget, :final propertyName)
            when propertyName.name == _sink =>
          realTarget,
        _ => null,
      };

  static const _sink = 'sink';

  void _handedOn(Expression? value) =>
      _resources[_fieldOf(value)]?._isReleased = true;
}
