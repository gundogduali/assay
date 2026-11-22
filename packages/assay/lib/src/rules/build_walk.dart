import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/syntactic_entity.dart';
import 'package:analyzer/dart/ast/token.dart';
import 'package:analyzer/dart/ast/visitor.dart';
import 'package:analyzer/dart/element/element.dart';
import 'package:analyzer/dart/element/type.dart';
import 'package:assay/src/rules/flutter_types.dart';
import 'package:assay/src/rules/under_condition.dart';

/// What a build must not do, with what a violation says of it.
enum SideEffect {
  /// A controller is created.
  controllerCreated(
    message:
        'This creates a controller each time the widget is built: the one '
        'before it is lost with what it held, and is never released.',
    howToFix:
        "Create it once, as a field of a State or in its 'initState', and "
        "release it in 'dispose'.",
  ),

  /// A future is started.
  futureStarted(
    message:
        'This starts a future each time the widget is built, so its work '
        'starts again at every rebuild.',
    howToFix:
        "Start it once, in 'initState' or in a callback, keep the future in "
        'a field and read the field here.',
  ),

  /// `setState` is called.
  setStateCalled(
    message:
        "This 'setState' call runs while the widget is being built, where "
        'it throws.',
    howToFix:
        'Call it from a callback, such as the handler of a button; while '
        'building, use the new value directly.',
  );

  const SideEffect({required this.message, required this.howToFix});

  /// What is wrong at a violation of this kind.
  final String message;

  /// One line that says how to fix a violation of this kind.
  final String howToFix;
}

/// Whether [type] is the future of `dart:async`.
bool _isFuture(DartType? type) => type != null && type.isDartAsyncFuture;

/// Whether [type] is the future of `dart:async` or a subtype of it, such as
/// the future an animation controller gives.
bool _isOrImplementsFuture(DartType? type) =>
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

/// Walks what runs while one widget is built and notes each side effect in
/// it.
///
/// It leaves out each function that the build only passes on, and goes on
/// into each method of the class that is called on the object itself.
final class BuildWalk extends RecursiveAstVisitor<void> {
  /// Creates the walk of a build in a class that declares the given
  /// methods. It notes each side effect in the given map.
  BuildWalk(this._methods, this._found);

  /// The methods the class declares, by their elements.
  final Map<Element, MethodDeclaration> _methods;

  /// The place of each side effect, with its kind.
  final Map<SyntacticEntity, SideEffect> _found;

  /// The methods that are walked already, each with whether a walk reached
  /// it with no condition above it.
  final Map<MethodDeclaration, bool> _walked = {};

  /// Whether a condition decides if the method that is being walked runs:
  /// the call that led to it, or one before that, stands under a condition.
  bool _isCalledUnderCondition = false;

  /// Walks the body of [method], which is reached under a condition or not.
  /// A method is walked once, and once more when it was reached only under
  /// a condition before and is now reached under none.
  void walk(MethodDeclaration method, {bool underCondition = false}) {
    final reachedFreely = _walked[method];
    if (reachedFreely != null && (reachedFreely || underCondition)) return;
    _walked[method] = !underCondition;
    final around = _isCalledUnderCondition;
    _isCalledUnderCondition = underCondition;
    method.body.accept(this);
    _isCalledUnderCondition = around;
  }

  @override
  void visitFunctionExpression(FunctionExpression node) {
    if (_runsWithTheBuild(node)) super.visitFunctionExpression(node);
  }

  /// Whether [function], a function inside what is walked, runs while the
  /// widget is built: it returns a widget and so builds a part of it, or it
  /// is a function literal that is called where it stands and does not
  /// suspend.
  static bool _runsWithTheBuild(FunctionExpression function) {
    final returned =
        function.declaredFragment?.element.returnType ??
        switch (function.staticType) {
          FunctionType(:final returnType) => returnType,
          _ => null,
        };
    return isFlutterWidget(returned) ||
        (_isCalledWhereItStands(function) && !function.body.isAsynchronous);
  }

  static bool _isCalledWhereItStands(FunctionExpression function) {
    AstNode inner = function;
    var outer = function.parent;
    while (outer is ParenthesizedExpression) {
      inner = outer;
      outer = outer.parent;
    }
    return outer is FunctionExpressionInvocation && outer.function == inner;
  }

  @override
  void visitMethodInvocation(MethodInvocation node) {
    final target = node.realTarget?.unParenthesized;
    final element = node.methodName.element;
    final isSetState =
        (target == null ||
            target is ThisExpression ||
            target is SuperExpression) &&
        isFlutterMember(element, of: _stateClass, named: _setState);
    if (isSetState) {
      _found[node.methodName] = SideEffect.setStateCalled;
    } else if (_startsFuture(node)) {
      _note(node, node.methodName, SideEffect.futureStarted);
    }
    if (target == null || target is ThisExpression) {
      final method = _methods[element?.baseElement];
      if (method != null) {
        walk(method, underCondition: _isDecidedByCondition(node));
      }
    }
    super.visitMethodInvocation(node);
  }

  /// Whether the call [node] starts a future: what it calls is declared to
  /// return a `Future`.
  ///
  /// A call on a future starts none, the future was started elsewhere; nor
  /// does a static method of `Future`, which only combines futures. A
  /// declaration that returns a type parameter is not declared to return a
  /// future, also where the call gives one.
  static bool _startsFuture(MethodInvocation node) {
    if (_isOrImplementsFuture(node.realTarget?.staticType)) return false;
    final called = node.methodName.element?.baseElement;
    if (called is ExecutableElement &&
        _isFutureClass(called.enclosingElement)) {
      return false;
    }
    final declared = switch (called) {
      PropertyAccessorElement() => null,
      ExecutableElement(:final returnType) => returnType,
      // The `call` of a function, as in `onLoad?.call()`.
      null when node.methodName.name == _call =>
        switch (node.staticInvokeType) {
          FunctionType(:final returnType) => returnType,
          _ => null,
        },
      _ => null,
    };
    return _isFuture(declared);
  }

  @override
  void visitInstanceCreationExpression(InstanceCreationExpression node) {
    final type = node.staticType;
    if (_isController(type)) {
      _note(node, node.constructorName, SideEffect.controllerCreated);
    } else if (_isFuture(type) &&
        !_constructorsOfDoneFutures.contains(node.constructorName.name?.name)) {
      _note(node, node.constructorName, SideEffect.futureStarted);
    }
    super.visitInstanceCreationExpression(node);
  }

  @override
  void visitFunctionExpressionInvocation(FunctionExpressionInvocation node) {
    final function = node.function.unParenthesized;
    final place = function is FunctionExpression
        ? _keywordOfAsynchronous(function)
        : _holderOfFutureFunction(function);
    if (place != null) _note(node, place, SideEffect.futureStarted);
    super.visitFunctionExpressionInvocation(node);
  }

  /// The keyword that makes [function] one whose call starts a future, or
  /// `null` when it is not asynchronous or is a generator.
  static Token? _keywordOfAsynchronous(FunctionExpression function) {
    final body = function.body;
    return body.isAsynchronous && !body.isGenerator ? body.keyword : null;
  }

  /// The name in [function], what a call calls, of a variable, a field or a
  /// getter that holds a function declared to return a future. `null` when
  /// [function] is anything else.
  static SimpleIdentifier? _holderOfFutureFunction(Expression function) {
    final holder = switch (function) {
      SimpleIdentifier() => function,
      PrefixedIdentifier(:final identifier) => identifier,
      PropertyAccess(:final propertyName) => propertyName,
      _ => null,
    };
    final declared = switch (holder?.element?.baseElement) {
      GetterElement(returnType: FunctionType(:final returnType)) => returnType,
      VariableElement(type: FunctionType(:final returnType)) => returnType,
      _ => null,
    };
    return _isFuture(declared) ? holder : null;
  }

  /// Whether [type] is a controller: a change notifier or the animation
  /// controller of Flutter, or the stream controller of `dart:async`, by
  /// itself or by a supertype.
  static bool _isController(DartType? type) {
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

  static bool _isStreamController(InterfaceElement element) =>
      element.name == 'StreamController' && element.library.isDartAsync;

  /// Notes that [value], an expression, is a side effect of the kind [kind]
  /// at [place], unless a condition decides on it and nothing here uses it.
  void _note(Expression value, SyntacticEntity place, SideEffect kind) {
    if (!_isLeftToCondition(value, kind)) _found[place] = kind;
  }

  /// Whether [value], a controller or a future, is one that a condition
  /// decides on and that nothing here uses: it is assigned to a field or to
  /// a top-level variable, or it is a future that nothing takes, and it
  /// stands under a condition. An assignment with `??=` is its own
  /// condition.
  ///
  /// The condition is not read: it is taken to let the code run once, or
  /// when something has changed.
  bool _isLeftToCondition(Expression value, SideEffect kind) {
    final whole = _whole(value);
    final outer = whole.parent;
    if (outer is AssignmentExpression && outer.rightHandSide == whole) {
      final isKept = switch (outer.writeElement?.baseElement) {
        PropertyAccessorElement() ||
        FieldElement() ||
        TopLevelVariableElement() => true,
        _ => false,
      };
      return isKept &&
          switch (outer.operator.type) {
            TokenType.QUESTION_QUESTION_EQ => true,
            TokenType.EQ => _isDecidedByCondition(outer),
            _ => false,
          };
    }
    return kind == SideEffect.futureStarted &&
        outer is ExpressionStatement &&
        _isDecidedByCondition(outer);
  }

  /// The expression that is [value] and nothing more: [value] with the
  /// parentheses around it and the cascades on it and, for a future, with
  /// the calls on it and the `unawaited` that takes it.
  static Expression _whole(Expression value) {
    final outer = value.parent;
    return switch (outer) {
      ParenthesizedExpression() => _whole(outer),
      CascadeExpression() when outer.target == value => _whole(outer),
      MethodInvocation()
          when outer.realTarget == value &&
              _isOrImplementsFuture(value.staticType) =>
        _whole(outer),
      ArgumentList(parent: final MethodInvocation call)
          when _isUnawaited(call) =>
        _whole(call),
      _ => value,
    };
  }

  /// Whether [call] is a call of the `unawaited` of `dart:async`.
  static bool _isUnawaited(MethodInvocation call) {
    final called = call.methodName.element;
    return called is TopLevelFunctionElement &&
        called.name == 'unawaited' &&
        called.library.isDartAsync;
  }

  /// Whether a condition decides if [node] runs when the widget is built:
  /// it stands under a condition in its method, or the method is called
  /// under one.
  bool _isDecidedByCondition(AstNode node) =>
      _isCalledUnderCondition || isUnderCondition(node);

  static const _stateClass = 'State';
  static const _setState = 'setState';
  static const _call = 'call';

  /// The classes of Flutter that are controllers.
  static const _flutterControllers = ['ChangeNotifier', 'AnimationController'];

  /// The named constructors of `Future` that give a future which is done
  /// and run nothing.
  static const _constructorsOfDoneFutures = {'value', 'error', 'syncValue'};
}
