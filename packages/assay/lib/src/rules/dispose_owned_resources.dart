import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/token.dart';
import 'package:analyzer/dart/ast/visitor.dart';
import 'package:analyzer/dart/element/element.dart';
import 'package:assay/src/rule_core/resolved_unit.dart';
import 'package:assay/src/rule_core/rule.dart';
import 'package:assay/src/rule_core/rule_parameters.dart';
import 'package:assay/src/rule_core/tier.dart';
import 'package:assay/src/rule_core/violation.dart';
import 'package:assay/src/rules/flutter_types.dart';
import 'package:assay/src/rules/resource_types.dart';

/// Reports each resource that a Flutter `State` creates and never releases.
///
/// A resource is a field of a class that extends `State`, of a type that
/// has to be released: a subscription, a timer or a stream controller of
/// `dart:async`, a change notifier of Flutter (the text, scroll, page and
/// tab controllers, the focus node and the value notifier are such), its
/// animation controller or its ticker, and each type that
/// [extraDisposables] names. A type counts by itself and by its supertypes.
///
/// The State creates the resource when a constructor call, or the `listen`
/// call that gives a subscription, is assigned to the field anywhere in the
/// class. A field that only ever takes a value handed in from outside, such
/// as one of the widget, is not the State's to release.
///
/// The State releases the resource when its `dispose`, or a method of the
/// class that `dispose` calls, calls a method on the field that releases
/// it, or hands the field on: as an argument, in a collection, or to a
/// local variable. A method releases it when it is the release method of
/// the type, or when its name says release: `dispose`, `cancel` or `close`,
/// or a name with one of them as a word, whatever declares it. The same
/// call on the `sink` of the field counts as well.
///
/// Each violation covers the name of the field where it is declared.
final class DisposeOwnedResources extends Rule {
  /// Creates the rule.
  const DisposeOwnedResources();

  /// The rule parameter that names the resource types of the project's own,
  /// each with the method that releases it.
  static const extraDisposables = StringMapRuleParameter(
    name: 'extra_disposables',
    defaultValue: {},
    description:
        "Resource types of the project's own: for the name of each type, "
        'the name of the method that releases it.',
  );

  @override
  String get name => 'dispose_owned_resources';

  @override
  Tier get tier => Tier.blocking;

  @override
  RuleScope get scope => RuleScope.flutter;

  @override
  String get message =>
      'This State creates the resource and never releases it, so the '
      'resource keeps running, and keeps what it holds alive, after the '
      'State is gone.';

  @override
  String get howToFix =>
      "Release it in the 'dispose' of the State, before 'super.dispose()': "
      "call its 'dispose', 'cancel' or 'close'.";

  @override
  RuleParameterSchema get parameterSchema =>
      const RuleParameterSchema([extraDisposables]);

  @override
  List<Violation> violationsIn(ResolvedUnit unit, RuleParameters parameters) {
    final unreleased = <VariableDeclaration>[];
    unit.unit.accept(
      _StateClassVisitor(
        unreleased,
        ResourceTypes(parameters.valueOf(extraDisposables)),
      ),
    );
    return [for (final field in unreleased) violationAt(unit, field.name)];
  }
}

/// Collects, from every class that extends Flutter's `State`, the fields
/// that are resources the class creates and never releases, in source order.
final class _StateClassVisitor extends RecursiveAstVisitor<void> {
  _StateClassVisitor(this._unreleased, this._types);

  final List<VariableDeclaration> _unreleased;
  final ResourceTypes _types;

  @override
  void visitClassDeclaration(ClassDeclaration node) {
    final element = node.declaredFragment?.element;
    if (element == null || !isOrExtendsFlutterClass(element, _stateClass)) {
      return;
    }
    final resources = _resourcesOf(node);
    if (resources.isEmpty) return;

    node.accept(_CreationFinder(resources));
    final releases = _ReleaseFinder(resources);
    for (final method in _reachableFromDispose(node)) {
      method.body.accept(releases);
    }
    _unreleased.addAll([
      for (final resource in resources.values)
        if (resource.isCreated && !resource.isReleased) resource.declaration,
    ]);
  }

  /// The fields of the class [node] that are resources: the fields of an
  /// instance whose type has to be released.
  Map<FieldElement, _Resource> _resourcesOf(ClassDeclaration node) {
    final resources = <FieldElement, _Resource>{};
    for (final member in node.body.members) {
      if (member is! FieldDeclaration || member.isStatic) continue;
      for (final variable in member.fields.variables) {
        final field = variable.declaredFragment?.element;
        if (field is! FieldElement) continue;
        final releaseMethods = _types.releaseMethodsOf(field.type);
        if (releaseMethods.isEmpty) continue;
        resources[field] = _Resource(variable, releaseMethods);
      }
    }
    return resources;
  }

  /// The `dispose` method of the class [node], with every method of the
  /// class that it calls on the state itself, directly or through another
  /// one of them. Empty when the class declares no `dispose`.
  static List<MethodDeclaration> _reachableFromDispose(ClassDeclaration node) {
    final methods = <Element, MethodDeclaration>{
      for (final member in node.body.members)
        if (member is MethodDeclaration && !member.isStatic)
          ?member.declaredFragment?.element: member,
    };
    final reached = <MethodDeclaration>{
      for (final method in methods.values)
        if (_isDispose(method)) method,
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

  /// Whether [method] is the method named `dispose`, and no getter or
  /// setter of that name.
  static bool _isDispose(MethodDeclaration method) =>
      method.name.lexeme == _dispose && !method.isGetter && !method.isSetter;

  static const _stateClass = 'State';
  static const _dispose = 'dispose';
}

/// One field that is a resource.
final class _Resource {
  _Resource(this.declaration, this.releaseMethods);

  /// Where the field is declared.
  final VariableDeclaration declaration;

  /// The names of the methods that release it by its type.
  final Set<String> releaseMethods;

  /// Whether a call of a method named [name] on the field releases it: the
  /// method is one that releases its type, or its name says release. Which
  /// method the name stands for is not looked at; it may be one of a
  /// subtype or of an extension.
  bool isReleasedBy(String name) =>
      releaseMethods.contains(name) || ResourceTypes.saysRelease(name);

  /// Whether the class assigns a resource it creates to the field.
  bool isCreated = false;

  /// Whether the class releases the field, or hands it on, where it is
  /// disposed.
  bool isReleased = false;
}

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

/// Marks each resource that the class creates: a constructor call, or the
/// `listen` call that gives a subscription, is assigned to its field, in the
/// declaration of the field, in an initializer of a constructor or in an
/// assignment anywhere in the class.
final class _CreationFinder extends RecursiveAstVisitor<void> {
  _CreationFinder(this._resources);

  final Map<FieldElement, _Resource> _resources;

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
    _assigned(switch (written) {
      final FieldElement field => field,
      PropertyAccessorElement(:final FieldElement variable) => variable,
      _ => null,
    }, node.rightHandSide);
    super.visitAssignmentExpression(node);
  }

  void _assigned(FieldElement? field, Expression? value) {
    final resource = _resources[field];
    if (resource != null && value != null && _creates(value)) {
      resource.isCreated = true;
    }
  }

  /// Whether [value] is, or can be, a resource that is created right there:
  /// a constructor call, also one written as a dot shorthand, the `listen`
  /// call that gives a subscription, a cascade on one of them, or a `??` or
  /// a conditional expression with one of them among its operands.
  static bool _creates(Expression value) => switch (value.unParenthesized) {
    InstanceCreationExpression() || DotShorthandConstructorInvocation() => true,
    MethodInvocation(:final methodName, :final staticType) =>
      methodName.name == _listen && ResourceTypes.isSubscription(staticType),
    CascadeExpression(:final target) => _creates(target),
    AsExpression(:final expression) => _creates(expression),
    ConditionalExpression(:final thenExpression, :final elseExpression) =>
      _creates(thenExpression) || _creates(elseExpression),
    BinaryExpression(:final leftOperand, :final operator, :final rightOperand)
        when operator.type == TokenType.QUESTION_QUESTION =>
      _creates(leftOperand) || _creates(rightOperand),
    _ => false,
  };

  static const _listen = 'listen';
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

  final Map<FieldElement, _Resource> _resources;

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
    if (resource != null && resource.isReleasedBy(member.name)) {
      resource.isReleased = true;
    }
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
      _resources[_fieldOf(value)]?.isReleased = true;
}
