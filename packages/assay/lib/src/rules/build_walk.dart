import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/syntactic_entity.dart';
import 'package:analyzer/dart/ast/token.dart';
import 'package:analyzer/dart/ast/visitor.dart';
import 'package:analyzer/dart/element/element.dart';
import 'package:analyzer/dart/element/type.dart';
import 'package:assay/src/rules/flutter_types.dart';
import 'package:assay/src/rules/side_effect.dart';
import 'package:assay/src/rules/side_effect_forms.dart';
import 'package:assay/src/rules/under_condition.dart';
import 'package:assay/src/rules/where_values_end.dart';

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
    } else if (startsFuture(node)) {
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

  @override
  void visitInstanceCreationExpression(InstanceCreationExpression node) {
    if (_hasSuspended) return;
    if (createsController(node)) {
      _note(node, node.constructorName, SideEffect.controllerCreated);
    } else if (createsRunningFuture(node)) {
      _note(node, node.constructorName, SideEffect.futureStarted);
    }
    final stream = streamMadeFor(node);
    if (stream != null) _found[stream] = SideEffect.streamMade;
    super.visitInstanceCreationExpression(node);
  }

  @override
  void visitFunctionExpressionInvocation(FunctionExpressionInvocation node) {
    if (_hasSuspended) return;
    final function = node.function.unParenthesized;
    final place = function is FunctionExpression
        ? keywordOfAsynchronous(function)
        : holderOfFutureFunction(function);
    if (place != null) _note(node, place, SideEffect.futureStarted);
    super.visitFunctionExpressionInvocation(node);
  }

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
  /// when it is asynchronous. A value that is set up in a local variable
  /// under a condition and then assigned from it is left to that condition
  /// like one that is assigned at once.
  ///
  /// The condition is not read: it is taken to let the code run once, or
  /// when something has changed.
  bool _isLeftToCondition(Expression value, SideEffect kind) {
    final whole = _whole(value);
    if (_isLeftWithItsMethod(whole) || _isKeptThroughVariable(whole)) {
      return true;
    }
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

  /// Whether [whole] is the value a local variable starts with under a
  /// condition, where the function around it then assigns that variable to
  /// what is kept, as in `final created = Controller(); _kept = created;`
  /// inside an `if`.
  bool _isKeptThroughVariable(Expression whole) =>
      _isDecidedByCondition(whole) &&
      assignmentsOfVariableStartingWith(whole).any(_isKept);

  /// Whether what [assignment] writes to is kept from one build to the
  /// next: a field or a top-level variable, or an entry of a collection that
  /// one of them holds, as in `_futures[id] ??= load()`.
  static bool _isKept(AssignmentExpression assignment) {
    final written = assignment.leftHandSide.unParenthesized;
    final kept = written is IndexExpression
        ? nameIn(_withoutNullAssertion(written.realTarget))?.element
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
  /// parentheses around it, the cascades on it and the `??` it is one side
  /// of, which gives it or what stands in for it, and, for a future, with
  /// the calls on it and the `unawaited` that takes it.
  static Expression _whole(Expression value) {
    final outer = value.parent;
    return switch (outer) {
      ParenthesizedExpression() => _whole(outer),
      BinaryExpression(:final operator)
          when operator.type == TokenType.QUESTION_QUESTION =>
        _whole(outer),
      CascadeExpression() when outer.target == value => _whole(outer),
      MethodInvocation()
          when outer.realTarget == value &&
              isOrImplementsFuture(value.staticType) =>
        _whole(outer),
      ArgumentList(parent: final MethodInvocation call)
          when isUnawaited(call) =>
        _whole(call),
      _ => value,
    };
  }

  /// Whether a condition decides if [node] runs when the widget is built:
  /// it stands under a condition in its method, or the method is called
  /// under one.
  bool _isDecidedByCondition(AstNode node) =>
      _reach != _Reach.freely || isUnderCondition(node);

  static const _stateClass = 'State';
  static const _setState = 'setState';
}
