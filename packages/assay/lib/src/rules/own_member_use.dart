/// Whether a name is a use of a member of the object itself: what the rules
/// of Flutter scope ask of code that reads its widget or its state.
library;

import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/element/element.dart';

/// Whether [node] names a member of an instance of a class, a field, a
/// getter or a method, with no target or on `this`.
bool namesOwnMember(SimpleIdentifier node) {
  final element = node.element;
  if (element is! ExecutableElement ||
      element.isStatic ||
      element.enclosingElement is! InterfaceElement) {
    return false;
  }
  return switch (node.parent) {
    PrefixedIdentifier(:final identifier) => identifier != node,
    PropertyAccess(:final propertyName, :final target) =>
      propertyName != node || target is ThisExpression,
    MethodInvocation(:final methodName, :final target) =>
      methodName != node || target == null || target is ThisExpression,
    _ => true,
  };
}
