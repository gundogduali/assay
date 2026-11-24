/// What the cases of a switch on a closed type cover: the values of an
/// enum, or the classes of a sealed type, and null.
library;

import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/element/element.dart';
import 'package:analyzer/dart/element/type.dart';
import 'package:analyzer/dart/element/type_system.dart';

/// The member of a nullable closed type that stands for null.
const Object nullMember = _Null();

final class _Null {
  const _Null();
}

/// The members of the closed type that [element] declares: the values of an
/// enum, or the classes that a value of a sealed class can have, each a
/// class of its library that is not sealed itself; `null` where [element]
/// is neither, or where a class of the sealed type is generic or a subtype
/// of it is an enum or a mixin, whose values the rule does not count.
List<Object>? closedMembersOf(InterfaceElement element) {
  if (element is EnumElement) {
    return element.typeParameters.isEmpty ? [...element.constants] : null;
  }
  if (element is! ClassElement || !element.isSealed) return null;
  return _classesOf(element, depth: 0);
}

List<Object>? _classesOf(ClassElement sealed, {required int depth}) {
  final library = sealed.library;
  if (depth > _deepestNesting ||
      sealed.typeParameters.isNotEmpty ||
      [
        ...library.enums,
        ...library.mixins,
        ...library.extensionTypes,
      ].any((other) => _isDirectSubtype(other, sealed))) {
    return null;
  }
  final classes = <Object>[];
  for (final subtype in library.classes) {
    if (!_isDirectSubtype(subtype, sealed)) continue;
    if (subtype.typeParameters.isNotEmpty) return null;
    if (!subtype.isSealed) {
      classes.add(subtype);
      continue;
    }
    final below = _classesOf(subtype, depth: depth + 1);
    if (below == null) return null;
    classes.addAll(below);
  }
  return classes;
}

/// The deepest that sealed classes nest under one another for the rule to
/// count their classes.
const _deepestNesting = 4;

bool _isDirectSubtype(InterfaceElement element, ClassElement of) =>
    element != of &&
    [
      ?element.supertype,
      ...element.interfaces,
      ...element.mixins,
    ].any((type) => type.element == of);

/// Whether [pattern] matches every value: `_`, or a variable without a
/// type.
bool isCatchAll(DartPattern pattern) => switch (pattern) {
  ParenthesizedPattern(:final pattern) => isCatchAll(pattern),
  WildcardPattern(:final type) ||
  DeclaredVariablePattern(:final type) => type == null,
  _ => false,
};

/// The members of [left] that a case names: the [constant] of a case of a
/// switch statement in the old form, or the [pattern] of a case, with or
/// without a `when` clause. An object pattern names its class also where it
/// tests a field.
Iterable<Object> namedBy(
  TypeSystem system,
  Set<Object> left, {
  DartPattern? pattern,
  Expression? constant,
}) {
  if (constant != null) return [?_memberNamedBy(constant)];
  return switch (pattern) {
    null => const [],
    ParenthesizedPattern(:final pattern) => namedBy(
      system,
      left,
      pattern: pattern,
    ),
    LogicalOrPattern(:final leftOperand, :final rightOperand) => [
      ...namedBy(system, left, pattern: leftOperand),
      ...namedBy(system, left, pattern: rightOperand),
    ],
    ConstantPattern(:final expression) => [?_memberNamedBy(expression)],
    ObjectPattern(:final type) => _ofType(system, left, type.type),
    WildcardPattern(:final type?) ||
    DeclaredVariablePattern(:final type?) => _ofType(system, left, type.type),
    _ => const [],
  };
}

/// The members of [left] that are values of [type].
Iterable<Object> _ofType(TypeSystem system, Set<Object> left, DartType? type) {
  if (type == null) return const [];
  return left.where((member) {
    final memberType = switch (member) {
      FieldElement(:final type) => type,
      InterfaceElement(:final thisType) => thisType,
      _ => null,
    };
    return memberType != null && system.isSubtypeOf(memberType, type);
  }).toList();
}

/// The value of an enum or null that [expression] names, or `null` where it
/// names neither.
Object? _memberNamedBy(Expression expression) {
  if (expression is NullLiteral) return nullMember;
  final element = switch (expression) {
    SimpleIdentifier(:final element) ||
    PrefixedIdentifier(:final element) => element,
    PropertyAccess(:final propertyName) ||
    DotShorthandPropertyAccess(:final propertyName) => propertyName.element,
    _ => null,
  };
  final field = element is GetterElement ? element.variable : element;
  return field is FieldElement && field.isEnumConstant ? field : null;
}
