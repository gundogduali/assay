/// What may release a resource of a Flutter `State` where the rule
/// `dispose_owned_resources` does not look: what its fix must leave alone,
/// so that a release it adds is never a second one.
library;

import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/token.dart';
import 'package:analyzer/dart/ast/visitor.dart';
import 'package:analyzer/dart/element/element.dart';
import 'package:analyzer/dart/element/type.dart';
import 'package:assay/src/rules/flutter_types.dart';
import 'package:assay/src/rules/owned_resources.dart';

/// Whether another class may release the resources of the `State` [node]:
/// a class or a mixin among its supertypes that is not of the Flutter
/// framework declares a `dispose`, as a mixin or a base class does that
/// releases a field through a getter which the field overrides; or a class
/// of the same file extends the `State`, whose own `dispose` may release
/// them before it calls this one.
bool mayBeReleasedByAnotherClass(ClassDeclaration node) {
  final element = node.declaredFragment?.element;
  if (element == null) return true;
  for (final type in _supertypesOf(element)) {
    final supertype = type.element;
    if (!isDeclaredInFlutter(supertype) &&
        supertype.getMethod(disposeName) != null) {
      return true;
    }
  }
  final unit = node.root;
  return unit is CompilationUnit &&
      unit.declarations.whereType<ClassDeclaration>().any(
        (other) =>
            other != node &&
            (other.declaredFragment?.element.allSupertypes.any(
                  (supertype) => supertype.element == element,
                ) ??
                false),
      );
}

/// The superclasses of [element] and the mixins that each of them and
/// [element] apply, nearest first.
Iterable<InterfaceType> _supertypesOf(InterfaceElement element) sync* {
  yield* element.mixins.reversed;
  for (var type = element.supertype; type != null;) {
    yield type;
    yield* type.element.mixins.reversed;
    type = type.element.supertype;
  }
}

/// The members of [resources], fields of the `State` [node], that the
/// class may release where its `dispose` does not reach, or that it reads
/// under another name.
///
/// A resource is released out of the sight of `dispose` where a member of
/// the class that `dispose` does not reach calls a method on the field, or
/// on its `sink`, that releases it, or tears that method off: in
/// `deactivate`, in a callback that `initState` registers, in a method that
/// `dispose` hands on by its name. It is read under another name where the
/// class returns the field, from a getter or from any function, or gives it
/// to a variable, to another field, to a record or to a map: a release
/// under that name is not seen.
Set<OwnedResource> releasedOutOfSight(
  ClassDeclaration node,
  List<OwnedResource> resources,
) {
  if (resources.isEmpty) return const {};
  final byField = {for (final each in resources) each.field: each};
  final reached = reachableFromDispose(node).toSet();
  final finder = _OutOfSightFinder(byField);
  for (final member in node.body.members) {
    finder.releasesCount = !reached.contains(member);
    member.accept(finder);
  }
  return finder.found;
}

/// Collects the resources that a part of a class releases or reads under
/// another name.
final class _OutOfSightFinder extends RecursiveAstVisitor<void> {
  _OutOfSightFinder(this._resources);

  final Map<FieldElement, OwnedResource> _resources;

  /// Whether a release in the part that is visited counts: it does outside
  /// what `dispose` reaches.
  bool releasesCount = true;

  /// The resources found.
  final Set<OwnedResource> found = {};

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
  void visitVariableDeclaration(VariableDeclaration node) {
    _named(node.initializer);
    super.visitVariableDeclaration(node);
  }

  @override
  void visitAssignmentExpression(AssignmentExpression node) {
    _named(node.rightHandSide);
    super.visitAssignmentExpression(node);
  }

  @override
  void visitReturnStatement(ReturnStatement node) {
    _named(node.expression);
    super.visitReturnStatement(node);
  }

  @override
  void visitExpressionFunctionBody(ExpressionFunctionBody node) {
    _named(node.expression);
    super.visitExpressionFunctionBody(node);
  }

  @override
  void visitRecordLiteral(RecordLiteral node) {
    for (final field in node.fields) {
      _named(field.fieldExpression);
    }
    super.visitRecordLiteral(node);
  }

  @override
  void visitMapLiteralEntry(MapLiteralEntry node) {
    _named(node.key);
    _named(node.value);
    super.visitMapLiteralEntry(node);
  }

  /// Notes a release where [member] is called on, or torn off from,
  /// [target]: a resource, or its sink.
  void _releasedBy(Expression? target, SimpleIdentifier member) {
    if (!releasesCount) return;
    final resource =
        _resources[fieldOf(target)] ?? _resources[fieldOf(_ofSink(target))];
    if (resource != null && resource.isReleasedBy(member.name)) {
      found.add(resource);
    }
  }

  /// Notes each resource whose field [value] may be.
  void _named(Expression? value) {
    for (final each in _valuesOf(value)) {
      if (_resources[fieldOf(each)] case final resource?) found.add(resource);
    }
  }

  /// What [value] may be: itself, the branches of a conditional expression
  /// or of `??`, the target of a cascade, the operand of a cast.
  static Iterable<Expression> _valuesOf(Expression? value) sync* {
    switch (value?.unParenthesized) {
      case null:
        return;
      case ConditionalExpression(:final thenExpression, :final elseExpression):
        yield* _valuesOf(thenExpression);
        yield* _valuesOf(elseExpression);
      case BinaryExpression(
            :final leftOperand,
            :final operator,
            :final rightOperand,
          )
          when operator.type == TokenType.QUESTION_QUESTION:
        yield* _valuesOf(leftOperand);
        yield* _valuesOf(rightOperand);
      case CascadeExpression(:final target):
        yield* _valuesOf(target);
      case AsExpression(:final expression):
        yield* _valuesOf(expression);
      case final Expression other:
        yield other;
    }
  }

  /// What [target] reads the `sink` of, or `null` where it reads no `sink`.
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
}
