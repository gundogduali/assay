/// The release call that the fix of `dispose_owned_resources` writes for a
/// resource, where it can decide one.
library;

import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/token.dart';
import 'package:analyzer/dart/element/element.dart';
import 'package:analyzer/dart/element/nullability_suffix.dart';
import 'package:analyzer/dart/element/type.dart';
import 'package:assay/src/rules/init_state_assignments.dart';
import 'package:assay/src/rules/owned_resources.dart';

/// The release call of one resource: the release method of its type,
/// called on its field.
final class ResourceRelease {
  const ResourceRelease._(
    this.resource,
    this.method, {
    required this.isNullable,
    required this.returnsFuture,
  });

  /// The resource it releases.
  final OwnedResource resource;

  /// The name of the method that releases it.
  final String method;

  /// Whether the field is nullable: the call is then written with `?.`.
  final bool isNullable;

  /// Whether the method returns a future, which the call then hands to
  /// `unawaited`.
  final bool returnsFuture;

  /// The call, such as `_controller.dispose()` or `_timer?.cancel()`.
  String get call =>
      '${resource.declaration.name.lexeme}${isNullable ? '?.' : '.'}'
      '$method()';
}

/// The release of [resource], a field of the `State` [node] in [library],
/// or `null` where the fix cannot decide it.
///
/// It decides it where three things hold:
///
/// - The release method is certain: the type of the field has exactly one,
///   by the table of the rule or by `extra_disposables`, and the type has
///   an instance method of that name that takes no argument it requires.
/// - The `State` certainly owns whatever the field holds when `dispose`
///   runs, see [_isOwnedForCertain]. A nullable field is released with
///   `?.`: the State created every value it can hold other than `null`,
///   and `null` needs no release.
/// - Nothing that `dispose` reaches may release the field already in a
///   form the rule does not follow, see [OwnedResource.mayBeReleasedUnseen].
ResourceRelease? releaseOf(
  OwnedResource resource,
  ClassDeclaration node,
  LibraryElement library,
) {
  final method = resource.releaseMethods.singleOrNull;
  final type = resource.field.type;
  if (method == null ||
      type is! InterfaceType ||
      resource.mayBeReleasedUnseen) {
    return null;
  }
  final element = type.lookUpMethod(method, library);
  if (element == null ||
      element.isStatic ||
      element.formalParameters.any((each) => each.isRequired) ||
      !_isOwnedForCertain(resource, node)) {
    return null;
  }
  final returned = element.returnType;
  return ResourceRelease._(
    resource,
    method,
    isNullable: type.nullabilitySuffix == NullabilitySuffix.question,
    returnsFuture:
        returned is InterfaceType &&
        (returned.isDartAsyncFuture || returned.isDartAsyncFutureOr),
  );
}

/// Whether the `State` [node] owns whatever its field of [resource] holds
/// when `dispose` runs.
///
/// It does where the class assigns the field one value apart from `null`,
/// with `=` or `??=`, and that value is a resource created right there
/// whenever it is evaluated, see [createsForCertain]. A field that the
/// class assigns in two places, such as one created in `initState` and
/// created again in `didUpdateWidget`, or that is handed in from outside in
/// one of them, is not owned for certain; nor is one that takes the widget's
/// controller when there is one, as in `widget.controller ??
/// TextEditingController()`.
///
/// A `late` field with an initializer is not owned for certain: the
/// resource is created where the field is first read, so a release in
/// `dispose` would create it there, and run what creates it, where nothing
/// read the field before. A `late` field with no initializer is owned for
/// certain only where the `initState` of the class assigns it
/// unconditionally: anywhere else, `dispose` may read it before it is
/// assigned, which throws.
bool _isOwnedForCertain(OwnedResource resource, ClassDeclaration node) {
  final assigned = [
    for (final each in resource.assignments)
      if (each.value.unParenthesized is! NullLiteral) each,
  ];
  if (assigned case [
    (:final value, :final operator),
  ] when _assigns.contains(operator) && createsForCertain(value)) {
    final declaration = resource.declaration;
    final isLate = switch (declaration.parent) {
      VariableDeclarationList(:final isLate) => isLate,
      _ => false,
    };
    return !isLate ||
        declaration.initializer == null &&
            fieldsAssignedInInitState(node).contains(resource.field);
  }
  return false;
}

const Set<TokenType> _assigns = {TokenType.EQ, TokenType.QUESTION_QUESTION_EQ};
