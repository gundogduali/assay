/// Which fields of a Flutter `State`, or of a mixin on one, its `initState`
/// assigns before anything else of the state can read them.
library;

import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/token.dart';
import 'package:analyzer/dart/ast/visitor.dart';
import 'package:analyzer/dart/element/element.dart';
import 'package:assay/src/rules/flutter_types.dart';

/// The fields of an instance that the `initState` of the class [node]
/// assigns unconditionally: each that a statement directly in the body of
/// the method assigns, before any statement that can return. Empty when the
/// class is no `State` of the Flutter framework, or its `initState` is not
/// its own, has no block body or is asynchronous.
Set<FieldElement> fieldsAssignedInInitState(ClassDeclaration node) {
  final element = node.declaredFragment?.element;
  if (element == null || !isOrExtendsFlutterClass(element, 'State')) {
    return const {};
  }
  return _assignedInInitStateOf(node.body.members);
}

/// The fields of an instance that the `initState` of the mixin [node]
/// assigns unconditionally, as [fieldsAssignedInInitState] decides for a
/// class. Empty when no type of the mixin's `on` clause is a `State` of the
/// Flutter framework, or a subclass of it.
Set<FieldElement> fieldsAssignedInMixinInitState(MixinDeclaration node) {
  final element = node.declaredFragment?.element;
  if (element == null ||
      !element.superclassConstraints.any(
        (constraint) => isOrExtendsFlutterClass(constraint.element, 'State'),
      )) {
    return const {};
  }
  return _assignedInInitStateOf(node.body.members);
}

/// The fields of an instance that the `initState` among [members] assigns
/// unconditionally. Empty when [members] hold no `initState`, or it has no
/// block body or is asynchronous.
Set<FieldElement> _assignedInInitStateOf(List<ClassMember> members) {
  final body = members
      .whereType<MethodDeclaration>()
      .where(_isInitState)
      .firstOrNull
      ?.body;
  if (body is! BlockFunctionBody || body.isAsynchronous || body.isGenerator) {
    return const {};
  }
  final fields = <FieldElement>{};
  for (final statement in body.block.statements) {
    if (_ReturnFinder.canReturn(statement)) break;
    if (statement is ExpressionStatement) {
      _addAssignedFields(statement.expression, fields);
    }
  }
  return fields;
}

/// Whether [method] is a method named `initState` of an instance, and no
/// getter or setter.
bool _isInitState(MethodDeclaration method) =>
    method.name.lexeme == 'initState' &&
    !method.isStatic &&
    !method.isGetter &&
    !method.isSetter;

/// Adds to [fields] each field of an instance that [expression] assigns
/// with `=`, written as a bare name or as a name on `this`: the expression
/// itself, and an assignment that is its assigned value, as in
/// `_first = _second = value`.
void _addAssignedFields(Expression expression, Set<FieldElement> fields) {
  var current = expression.unParenthesized;
  while (current is AssignmentExpression &&
      current.operator.type == TokenType.EQ) {
    final field = _ownFieldWrittenBy(current);
    if (field != null) fields.add(field);
    current = current.rightHandSide.unParenthesized;
  }
}

/// The field of an instance that [assignment] writes, when its left-hand
/// side is a bare name or a name on `this`; `null` otherwise.
FieldElement? _ownFieldWrittenBy(AssignmentExpression assignment) {
  final isOwnName = switch (assignment.leftHandSide) {
    SimpleIdentifier() => true,
    PropertyAccess(:final target?) => target is ThisExpression,
    _ => false,
  };
  if (!isOwnName) return null;
  final field = switch (assignment.writeElement?.baseElement) {
    final FieldElement field => field,
    PropertyAccessorElement(:final FieldElement variable) => variable,
    _ => null,
  };
  return field == null || field.isStatic ? null : field;
}

/// Finds a `return` statement in a statement, outside the closures and the
/// local functions it declares.
final class _ReturnFinder extends RecursiveAstVisitor<void> {
  bool _found = false;

  /// Whether [statement] is or holds a `return` of the function it is in.
  static bool canReturn(Statement statement) {
    final finder = _ReturnFinder();
    statement.accept(finder);
    return finder._found;
  }

  @override
  void visitReturnStatement(ReturnStatement node) => _found = true;

  @override
  void visitFunctionExpression(FunctionExpression node) {}
}
