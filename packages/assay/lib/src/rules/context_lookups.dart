/// The lookups through a `BuildContext` that search the widgets above it
/// for one widget, state or provided value, and which created widgets each
/// of them means.
library;

import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/element/element.dart';
import 'package:analyzer/dart/element/type.dart';
import 'package:assay/src/rules/flutter_types.dart';
import 'package:assay/src/rules/widget_arguments.dart';

/// The methods of a `BuildContext` that search for a widget of their type
/// argument.
const _exactTypeLookups = {
  'dependOnInheritedWidgetOfExactType',
  'getInheritedWidgetOfExactType',
  'findAncestorWidgetOfExactType',
};

/// The methods of an extension on a `BuildContext` that search for a
/// provided value of their first type argument.
const _providedValueLookups = {'read', 'watch', 'select'};

/// The static methods that search, through a context given to them, for a
/// widget of their class or a provided value.
const _staticLookups = {'of', 'maybeOf'};

/// One lookup through a `BuildContext`: the context it goes through and
/// what it searches for.
final class ContextLookup {
  ContextLookup._(
    this.context, {
    this.widgetClass,
    this.exactClass,
    this.value,
  });

  /// The lookup that [call] is, or `null` where it is none.
  static ContextLookup? of(MethodInvocation call) =>
      _staticLookupOf(call) ?? _contextMethodOf(call);

  /// The context the lookup goes through.
  final SimpleIdentifier context;

  /// The class whose widgets, of it or of a subclass, the lookup means.
  final InterfaceElement? widgetClass;

  /// The class whose widgets, of it alone, the lookup means.
  final InterfaceElement? exactClass;

  /// The type of the provided value the lookup means.
  final DartType? value;

  /// Whether [other] searches for what this lookup does, through the same
  /// context.
  bool isLike(ContextLookup other) =>
      context.element == other.context.element &&
      widgetClass == other.widgetClass &&
      exactClass == other.exactClass &&
      value == other.value;

  /// Whether the widget that [creation] makes is one the lookup means.
  bool means(InstanceCreationExpression creation) {
    final type = creation.staticType;
    if (type is! InterfaceType) return false;
    final element = type.element;
    if (exactClass case final exact?) return element == exact;
    if (widgetClass case final widget?) {
      return element == widget ||
          element.allSupertypes.any((supertype) => supertype.element == widget);
    }
    final provided = value;
    return provided != null && _provides(creation, provided);
  }
}

/// The lookup `X.of(context)` or `X.maybeOf(context)` that [call] is, or
/// `null`.
ContextLookup? _staticLookupOf(MethodInvocation call) {
  final owner = switch (call.target) {
    SimpleIdentifier(:final element) => element,
    PrefixedIdentifier(:final identifier) => identifier.element,
    _ => null,
  };
  final context = _contextArgumentOf(call);
  if (owner is! InterfaceElement || context == null || !_isStatic(call)) {
    return null;
  }
  final typeArguments = call.typeArgumentTypes ?? const [];
  if (typeArguments.isNotEmpty && _isProviderName(owner.name)) {
    return ContextLookup._(context, value: typeArguments.first);
  }
  return ContextLookup._(context, widgetClass: owner);
}

/// Whether [call] is of a static method named like a lookup.
bool _isStatic(MethodInvocation call) {
  final method = call.methodName.element;
  return method is MethodElement &&
      method.isStatic &&
      _staticLookups.contains(call.methodName.name);
}

/// The lookup through a method of the context that [call] is, or `null`.
ContextLookup? _contextMethodOf(MethodInvocation call) {
  final target = call.target;
  final method = call.methodName.element;
  final typeArgument = call.typeArgumentTypes?.firstOrNull;
  if (target is! SimpleIdentifier ||
      !isBuildContext(target.staticType) ||
      method == null ||
      typeArgument == null) {
    return null;
  }
  return _lookupBy(method, through: target, of: typeArgument);
}

/// The lookup that the method [method] of a context makes through
/// [through] for its type argument [of], or `null` where it makes none.
ContextLookup? _lookupBy(
  Element method, {
  required SimpleIdentifier through,
  required DartType of,
}) {
  final name = method.name;
  final ofFlutter = isDeclaredInFlutter(method);
  if (_exactTypeLookups.contains(name) && ofFlutter) {
    return of is InterfaceType
        ? ContextLookup._(through, exactClass: of.element)
        : null;
  }
  if (_providedValueLookups.contains(name) &&
      method.enclosingElement is ExtensionElement &&
      !ofFlutter) {
    return ContextLookup._(through, value: of);
  }
  return null;
}

/// The context that [call] is given as its first positional argument, as
/// a name; `null` where there is none.
SimpleIdentifier? _contextArgumentOf(MethodInvocation call) {
  final first = call.argumentList.arguments.firstOrNull;
  return first is SimpleIdentifier && isBuildContext(first.staticType)
      ? first
      : null;
}

/// Whether [type] is Flutter's `BuildContext` or a subtype of it.
bool isBuildContext(DartType? type) =>
    type is InterfaceType &&
    isOrExtendsFlutterClass(type.element, 'BuildContext');

bool _isProviderName(String? name) => name?.endsWith('Provider') ?? false;

/// Whether [creation] makes a provider of [value]: a widget of a class
/// named like a provider with [value] among its type arguments, or one
/// whose `providers` list holds such a provider.
bool _provides(InstanceCreationExpression creation, DartType value) {
  final type = creation.staticType;
  if (type is! InterfaceType || !_isProviderName(type.element.name)) {
    return false;
  }
  if (type.typeArguments.contains(value)) return true;
  final providers = namedArgumentOf(creation.argumentList, 'providers');
  final list = providers?.argumentExpression.unParenthesized;
  return list is ListLiteral &&
      list.elements.any(
        (element) =>
            element is InstanceCreationExpression && _provides(element, value),
      );
}
