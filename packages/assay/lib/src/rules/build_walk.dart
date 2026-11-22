import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/syntactic_entity.dart';
import 'package:analyzer/dart/ast/token.dart';
import 'package:analyzer/dart/ast/visitor.dart';
import 'package:analyzer/dart/element/element.dart';
import 'package:analyzer/dart/element/type.dart';
import 'package:assay/src/rules/flutter_types.dart';
import 'package:assay/src/rules/returned_values.dart';
import 'package:assay/src/rules/side_effect.dart';
import 'package:assay/src/rules/under_condition.dart';

/// How the build reaches a method of the class, from the way that leaves
/// nothing to a condition to the one that leaves the most.
enum _Reach {
  /// No condition decides whether the method runs.
  freely,

  /// A condition decides whether the method runs: the call that led to it,
  /// or one before that, stands under a condition.
  underCondition,

  /// A condition decides whether the method runs, and what the call that
  /// led to it gives is left to that condition.
  leftToCondition,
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
/// into each method of the class that is called on the object itself. Of a
/// method that suspends at an `await` it walks what runs before that: the
/// rest runs after the build.
final class BuildWalk extends RecursiveAstVisitor<void> {
  /// Creates the walk of a build in a class that declares the given
  /// methods. It notes each side effect in the given map.
  BuildWalk(this._methods, this._found);

  /// The methods the class declares, by their elements.
  final Map<Element, MethodDeclaration> _methods;

  /// The place of each side effect, with its kind.
  final Map<SyntacticEntity, SideEffect> _found;

  /// The methods that are walked already, each with the way it was reached
  /// that leaves the least to a condition.
  final Map<MethodDeclaration, _Reach> _walked = {};

  /// The method that is being walked.
  MethodDeclaration? _method;

  /// How the build reaches the method that is being walked.
  _Reach _reach = _Reach.freely;

  /// Whether the method that is being walked has suspended at an `await`:
  /// what follows it runs after the build.
  bool _hasSuspended = false;

  /// Walks the body of [build], the method that builds the widget.
  void walk(MethodDeclaration build) => _walk(build, _Reach.freely);

  /// Walks the body of [method], which the build reaches as [reach] says.
  /// A method is walked once, and once more each time it is then reached
  /// in a way that leaves less to a condition.
  void _walk(MethodDeclaration method, _Reach reach) {
    final before = _walked[method];
    if (before != null && before.index <= reach.index) return;
    _walked[method] = reach;
    final (methodAround, reachAround) = (_method, _reach);
    final hadSuspended = _hasSuspended;
    _method = method;
    _reach = reach;
    _hasSuspended = false;
    method.body.accept(this);
    _method = methodAround;
    _reach = reachAround;
    _hasSuspended = hadSuspended;
  }

  @override
  void visitAwaitExpression(AwaitExpression node) {
    super.visitAwaitExpression(node);
    _hasSuspended = true;
  }

  @override
  void visitForStatement(ForStatement node) {
    if (node.awaitKeyword == null) return super.visitForStatement(node);
    // An `await for` waits for its stream before its body runs.
    node.forLoopParts.accept(this);
    _hasSuspended = true;
  }

  @override
  void visitFunctionExpression(FunctionExpression node) {
    if (_hasSuspended) return;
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
    if (_hasSuspended) return;
    if (_isSetState(node)) {
      _found[node.methodName] = SideEffect.setStateCalled;
    } else if (_startsFuture(node)) {
      _note(node, node.methodName, SideEffect.futureStarted);
    }
    final target = node.realTarget?.unParenthesized;
    if (target == null || target is ThisExpression) {
      final method = _methods[node.methodName.element?.baseElement];
      if (method != null) _walk(method, _reachThrough(node));
    }
    super.visitMethodInvocation(node);
  }

  /// Whether [node] calls the `setState` of Flutter's `State` on the state
  /// itself.
  static bool _isSetState(MethodInvocation node) {
    final target = node.realTarget?.unParenthesized;
    return (target == null ||
            target is ThisExpression ||
            target is SuperExpression) &&
        isFlutterMember(
          node.methodName.element,
          of: _stateClass,
          named: _setState,
        );
  }

  /// How the build reaches the method of the class that [call] calls.
  _Reach _reachThrough(MethodInvocation call) {
    if (_isLeftToCondition(call, SideEffect.futureStarted)) {
      return _Reach.leftToCondition;
    }
    return _isDecidedByCondition(call) ? _Reach.underCondition : _Reach.freely;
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
    if (_hasSuspended) return;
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
    if (_hasSuspended) return;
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
    final holder = _nameIn(function);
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
  /// condition. The call of a method of the class is left to a condition in
  /// the same way, and then so is what that method returns, and all of it
  /// when it is asynchronous.
  ///
  /// The condition is not read: it is taken to let the code run once, or
  /// when something has changed.
  bool _isLeftToCondition(Expression value, SideEffect kind) {
    final whole = _whole(value);
    if (_isLeftWithItsMethod(whole)) return true;
    final outer = whole.parent;
    if (outer is AssignmentExpression && outer.rightHandSide == whole) {
      return _isKept(outer) &&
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

  /// Whether what [assignment] writes to is kept from one build to the
  /// next: a field or a top-level variable, or an entry of a collection that
  /// one of them holds, as in `_futures[id] ??= load()`.
  static bool _isKept(AssignmentExpression assignment) {
    final written = assignment.leftHandSide.unParenthesized;
    final kept = written is IndexExpression
        ? _nameIn(_withoutNullAssertion(written.realTarget))?.element
        : assignment.writeElement;
    return switch (kept?.baseElement) {
      PropertyAccessorElement() ||
      FieldElement() ||
      TopLevelVariableElement() => true,
      _ => false,
    };
  }

  /// The expression [expression] without the parentheses around it and the
  /// null assertions on it.
  static Expression _withoutNullAssertion(Expression expression) =>
      switch (expression.unParenthesized) {
        PostfixExpression(:final operand, :final operator)
            when operator.type == TokenType.BANG =>
          _withoutNullAssertion(operand),
        final plain => plain,
      };

  /// The name in [expression] of the variable, the field or the getter that
  /// it reads: the expression itself or its last part. `null` when
  /// [expression] is anything but a name or a name on something.
  static SimpleIdentifier? _nameIn(Expression expression) =>
      switch (expression) {
        SimpleIdentifier() => expression,
        PrefixedIdentifier(:final identifier) => identifier,
        PropertyAccess(:final propertyName) => propertyName,
        _ => null,
      };

  /// Whether [whole], in the method that is being walked, is left to the
  /// condition that the call of the method was left to. It is when that
  /// call was left to one and the method is asynchronous, because all it
  /// does is then the work of the future the call started, or [whole] is
  /// what the method returns.
  bool _isLeftWithItsMethod(Expression whole) {
    final method = _method;
    return method != null &&
        _reach == _Reach.leftToCondition &&
        (method.body.isAsynchronous || isReturnedBy(whole, method));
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
      _reach != _Reach.freely || isUnderCondition(node);

  static const _stateClass = 'State';
  static const _setState = 'setState';
  static const _call = 'call';

  /// The classes of Flutter that are controllers.
  static const _flutterControllers = ['ChangeNotifier', 'AnimationController'];

  /// The named constructors of `Future` that give a future which is done
  /// and run nothing.
  static const _constructorsOfDoneFutures = {'value', 'error', 'syncValue'};
}
