/// The forms in which code creates a controller, starts a future or gives
/// a builder of streams a stream anew: what the walk of a build recognises
/// as one of the three.
library;

import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/syntactic_entity.dart';
import 'package:analyzer/dart/ast/token.dart';
import 'package:analyzer/dart/element/element.dart';
import 'package:analyzer/dart/element/type.dart';
import 'package:assay/src/rules/flutter_types.dart';

/// Whether [type] is the future of `dart:async`.
bool _isFuture(DartType? type) => type != null && type.isDartAsyncFuture;

/// Whether [type] is the future of `dart:async` or a subtype of it, such as
/// the future an animation controller gives.
bool isOrImplementsFuture(DartType? type) =>
    type is InterfaceType &&
    (type.isDartAsyncFuture ||
        type.element.allSupertypes.any(
          (supertype) => supertype.isDartAsyncFuture,
        ));

/// Whether [element] is the future of `dart:async`.
bool _isFutureClass(Element? element) =>
    element is InterfaceElement &&
    element.name == 'Future' &&
    element.library.isDartAsync;

/// Whether the call [node] starts a future: what it calls is declared to
/// return a `Future`.
///
/// A call on a future starts none, the future was started elsewhere; nor
/// does a static method of `Future`, which only combines futures. A
/// declaration that returns a type parameter is not declared to return a
/// future, also where the call gives one.
bool startsFuture(MethodInvocation node) {
  if (isOrImplementsFuture(node.realTarget?.staticType)) return false;
  final called = node.methodName.element?.baseElement;
  if (called is ExecutableElement && _isFutureClass(called.enclosingElement)) {
    return false;
  }
  final declared = switch (called) {
    PropertyAccessorElement() => null,
    ExecutableElement(:final returnType) => returnType,
    // The `call` of a function, as in `onLoad?.call()`.
    null when node.methodName.name == _call => switch (node.staticInvokeType) {
      FunctionType(:final returnType) => returnType,
      _ => null,
    },
    _ => null,
  };
  return _isFuture(declared);
}

/// Whether the constructor call [node] gives a future that runs something:
/// a `Future` by any constructor but the ones that give one which is done.
bool createsRunningFuture(InstanceCreationExpression node) =>
    _isFuture(node.staticType) &&
    !_constructorsOfDoneFutures.contains(node.constructorName.name?.name);

/// The keyword that makes [function] one whose call starts a future, or
/// `null` when it is not asynchronous or is a generator.
Token? keywordOfAsynchronous(FunctionExpression function) {
  final body = function.body;
  return body.isAsynchronous && !body.isGenerator ? body.keyword : null;
}

/// The name in [function], what a call calls, of a variable, a field or a
/// getter that holds a function declared to return a future. `null` when
/// [function] is anything else.
SimpleIdentifier? holderOfFutureFunction(Expression function) {
  final holder = nameIn(function);
  final declared = switch (holder?.element?.baseElement) {
    GetterElement(returnType: FunctionType(:final returnType)) => returnType,
    VariableElement(type: FunctionType(:final returnType)) => returnType,
    _ => null,
  };
  return _isFuture(declared) ? holder : null;
}

/// The name in [expression] of the variable, the field or the getter that
/// it reads: the expression itself or its last part. `null` when
/// [expression] is anything but a name or a name on something.
SimpleIdentifier? nameIn(Expression expression) => switch (expression) {
  SimpleIdentifier() => expression,
  PrefixedIdentifier(:final identifier) => identifier,
  PropertyAccess(:final propertyName) => propertyName,
  _ => null,
};

/// Whether [call] is a call of the `unawaited` of `dart:async`.
bool isUnawaited(MethodInvocation call) {
  final called = call.methodName.element;
  return called is TopLevelFunctionElement &&
      called.name == 'unawaited' &&
      called.library.isDartAsync;
}

/// Whether the constructor call [node] creates a controller: a change
/// notifier or the animation controller of Flutter, or the stream controller
/// of `dart:async`, by itself or by a supertype.
bool createsController(InstanceCreationExpression node) {
  final type = node.staticType;
  if (type is! InterfaceType) return false;
  final element = type.element;
  return _flutterControllers.any(
        (name) => isOrExtendsFlutterClass(element, name),
      ) ||
      _isStreamController(element) ||
      element.allSupertypes.any(
        (supertype) => _isStreamController(supertype.element),
      );
}

/// The name of what makes the stream that the creation [node] of Flutter's
/// `StreamBuilder`, or of a widget that extends it, is given as its
/// `stream`, where that stream is made anew each time the creation runs: a
/// call, or a creation that is not constant, that gives a `Stream`. `null`
/// where [node] is no such creation, or its `stream` is a value read from a
/// variable, a field or a getter, which can be the same stream each time.
///
/// A call whose declaration returns a type parameter is not taken to make
/// a stream, also where it gives one.
SyntacticEntity? streamMadeFor(InstanceCreationExpression node) {
  final type = node.staticType;
  if (type is! InterfaceType ||
      !isOrExtendsFlutterClass(type.element, _streamBuilder)) {
    return null;
  }
  for (final argument in node.argumentList.arguments) {
    if (argument case NamedArgument(
      name: Token(lexeme: _stream),
      :final argumentExpression,
    )) {
      return _makerOfStream(argumentExpression.unParenthesized);
    }
  }
  return null;
}

/// The name of what [value] calls or creates, where it makes a stream.
SyntacticEntity? _makerOfStream(Expression value) {
  if (!_isOrImplementsStream(value.staticType)) return null;
  return switch (value) {
    MethodInvocation(:final methodName)
        when methodName.element is! PropertyAccessorElement &&
            !_returnsTypeParameter(methodName.element) =>
      methodName,
    FunctionExpressionInvocation(:final function)
        when !_returnsTypeParameter(value.element) =>
      function,
    InstanceCreationExpression(:final constructorName, isConst: false) =>
      constructorName,
    _ => null,
  };
}

bool _returnsTypeParameter(Element? element) =>
    element is ExecutableElement && element.returnType is TypeParameterType;

/// Whether [type] is the stream of `dart:async` or a subtype of it.
bool _isOrImplementsStream(DartType? type) =>
    type is InterfaceType &&
    (type.isDartAsyncStream ||
        type.element.allSupertypes.any(
          (supertype) => supertype.isDartAsyncStream,
        ));

const _streamBuilder = 'StreamBuilder';
const _stream = 'stream';

bool _isStreamController(InterfaceElement element) =>
    element.name == 'StreamController' && element.library.isDartAsync;

const _call = 'call';

/// The classes of Flutter that are controllers.
const _flutterControllers = ['ChangeNotifier', 'AnimationController'];

/// The named constructors of `Future` that give a future which is done
/// and run nothing.
const _constructorsOfDoneFutures = {'value', 'error', 'syncValue'};
