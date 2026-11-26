/// What the rules of stringification ask about a value that is made text:
/// whether its text is the default one of `Object`, whether it is a future
/// or a stream, and whether the text goes to a log.
library;

import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/element/element.dart';
import 'package:analyzer/dart/element/type.dart';
import 'package:assay/src/rule_core/rule_parameters.dart';
import 'package:assay/src/rules/side_effect_forms.dart';

/// The rule parameter that names further functions and methods that write
/// their arguments to a log.
const loggingCallsParameter = StringListRuleParameter(
  name: 'logging_calls',
  defaultValue: [],
  description:
      'The names of further functions and methods that write their '
      "arguments to a log, such as the methods of a project's own logger.",
);

/// The names of the functions and methods that write their arguments to a
/// log whatever declares them: `print` of `dart:core`, `debugPrint` of
/// Flutter and `log` of `dart:developer` or of a logger.
const _loggingNames = {'print', 'debugPrint', 'log'};

/// Whether a value of [type] is made text by the `toString` of `Object`,
/// "Instance of 'Name'", as far as the type tells: it is a class that is
/// neither abstract nor `Object` itself, and neither it nor a class or a
/// mixin above it declares a `toString`.
///
/// An abstract class, a sealed one among them, may stand for a subclass
/// that declares one, and an enum, a record, a function or a type
/// parameter has a text of its own or is not known.
bool showsDefaultText(DartType? type, LibraryElement library) {
  if (type is! InterfaceType) return false;
  final element = type.element;
  if (element is! ClassElement ||
      element.isAbstract ||
      element.isSealed ||
      type.isDartCoreObject ||
      type.isDartCoreNull) {
    return false;
  }
  final declaring = type.lookUpMethod('toString', library)?.enclosingElement;
  return declaring is InterfaceElement && declaring.thisType.isDartCoreObject;
}

/// Whether [type], or what it is but for `null`, is a future or a stream
/// of `dart:async`, or a subtype of one of them: a value whose text is
/// `Instance of 'Future<int>'`.
bool isFutureOrStream(DartType? type) {
  if (type is! InterfaceType) return false;
  return isOrImplementsFuture(type) ||
      type.isDartAsyncStream ||
      type.element.allSupertypes.any((one) => one.isDartAsyncStream);
}

/// Whether [node] is inside the body of a method named `toString`.
bool isInToString(AstNode node) =>
    node.thisOrAncestorMatching(
      (ancestor) =>
          ancestor is MethodDeclaration && ancestor.name.lexeme == 'toString',
    ) !=
    null;

/// Whether [node] is an argument, or inside one, of a call that writes its
/// arguments to a log: a function or a method named `print`, `debugPrint`
/// or `log`, any method of a logger, a value whose class is named
/// `Logger` or ends so, or a function or a method that [further] names.
bool isInLoggingCall(AstNode node, Set<String> further) =>
    node.thisOrAncestorMatching(
      (ancestor) =>
          ancestor is ArgumentList && isLoggingCall(ancestor.parent, further),
    ) !=
    null;

/// Whether [call] writes its arguments to a log, as [isInLoggingCall]
/// tells: a call of a method or a function by its name, or of a variable
/// or a field that holds a function, as Flutter declares `debugPrint`.
bool isLoggingCall(AstNode? call, Set<String> further) {
  final (name, receiver) = switch (call) {
    MethodInvocation(:final methodName, :final realTarget) => (
      methodName.name,
      realTarget,
    ),
    FunctionExpressionInvocation(function: SimpleIdentifier(:final name)) => (
      name,
      null,
    ),
    FunctionExpressionInvocation(
      function: PrefixedIdentifier(:final identifier, :final prefix),
    ) =>
      (identifier.name, prefix),
    FunctionExpressionInvocation(
      function: PropertyAccess(:final propertyName, :final realTarget),
    ) =>
      (propertyName.name, realTarget),
    _ => (null, null),
  };
  if (name == null) return false;
  if (_loggingNames.contains(name) || further.contains(name)) return true;
  final type = receiver?.staticType;
  return type is InterfaceType && (type.element.name ?? '').endsWith('Logger');
}
