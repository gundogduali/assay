import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/syntactic_entity.dart';
import 'package:analyzer/dart/ast/token.dart';
import 'package:analyzer/dart/ast/visitor.dart';
import 'package:analyzer/dart/element/element.dart';
import 'package:analyzer/dart/element/type.dart';
import 'package:assay/src/rule_core/resolved_unit.dart';
import 'package:assay/src/rule_core/rule.dart';
import 'package:assay/src/rule_core/rule_parameters.dart';
import 'package:assay/src/rule_core/tier.dart';
import 'package:assay/src/rule_core/violation.dart';
import 'package:assay/src/rules/flutter_types.dart';

/// Reports each side effect that runs while a widget is built: a controller
/// that is created, a future that is started and a `setState` call.
///
/// A widget is built by its `build` method: the method named `build` of a
/// class that extends Flutter's `Widget` or `State`, which returns a widget.
/// With it run, and are read with it:
///
/// - each function inside it that returns a widget, such as the builder
///   callback of a `Builder` or of a list, and each function literal that
///   is called where it stands;
/// - each method of the class that it calls on the object itself, directly
///   or through another one of them.
///
/// Any other function inside it is only passed on, such as the handler of a
/// button: it runs later, and nothing in it is reported.
///
/// A controller is created by a constructor call of a change notifier or of
/// the animation controller of Flutter, or of the stream controller of
/// `dart:async`. A type counts by itself and by its supertypes.
///
/// A future is started by a call of what is declared to return a `Future`,
/// by a constructor of `Future` that runs something, and by a function
/// literal marked `async` that is called where it stands. A call on a future
/// starts none, and neither does a call whose declaration returns a type
/// parameter.
///
/// A `setState` call is one of the `setState` of Flutter's `State` on the
/// state itself.
///
/// A controller or a future is not reported when a condition decides on it
/// and nothing where it stands uses it: it is assigned to a field or to a
/// top-level variable, or it is a future that nothing takes, and it stands
/// under a condition. The condition is not read; it is taken to let the code
/// run once, or when something has changed. Under a condition is what
/// stands inside an `if`, a conditional expression or a `switch`, or after an
/// `if` statement that can leave its function, and what a method does that is
/// called there; an assignment with `??=` is its own condition. A `setState`
/// call is reported under any condition.
///
/// Each violation covers the name of what is called: of the constructor, of
/// the function or method, the word `setState`, and for a function literal
/// the word `async`.
final class NoSideEffectsInBuild extends Rule {
  /// Creates the rule.
  const NoSideEffectsInBuild();

  @override
  String get name => 'no_side_effects_in_build';

  @override
  Tier get tier => Tier.blocking;

  @override
  RuleScope get scope => RuleScope.flutter;

  @override
  String get message =>
      'This runs each time the widget is built, and a widget is built again '
      'and again: building must not create a controller, start a future or '
      "call 'setState'.";

  @override
  String get howToFix =>
      "Do it once, in 'initState' or in a callback such as the handler of a "
      'button, and let the build only read what it left.';

  @override
  List<Violation> violationsIn(ResolvedUnit unit, RuleParameters parameters) {
    final found = <SyntacticEntity, _SideEffect>{};
    unit.unit.accept(_BuildMethodVisitor(found));
    final places = found.keys.toList()
      ..sort((a, b) => a.offset.compareTo(b.offset));
    return [
      for (final place in places)
        if (found[place] case final sideEffect?)
          _violationOf(sideEffect, violationAt(unit, place)),
    ];
  }

  /// The violation at the place of [general] that says what [sideEffect]
  /// does and how that one is fixed.
  static Violation _violationOf(_SideEffect sideEffect, Violation general) =>
      Violation(
        rule: general.rule,
        file: general.file,
        range: general.range,
        message: sideEffect.message,
        howToFix: sideEffect.howToFix,
      );
}

/// What a build must not do, with what a violation says of it.
enum _SideEffect {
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

  const _SideEffect({required this.message, required this.howToFix});

  /// What is wrong at a violation of this kind.
  final String message;

  /// One line that says how to fix a violation of this kind.
  final String howToFix;
}

/// Whether [type] is a widget of Flutter: its `Widget` or a subtype of it.
bool _isWidget(DartType? type) =>
    type is InterfaceType && isOrExtendsFlutterClass(type.element, 'Widget');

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

/// Finds every `build` method of a widget or of a State and walks what runs
/// with it.
final class _BuildMethodVisitor extends RecursiveAstVisitor<void> {
  _BuildMethodVisitor(this._found);

  final Map<SyntacticEntity, _SideEffect> _found;

  @override
  void visitMethodDeclaration(MethodDeclaration node) {
    if (!_isBuild(node)) return;
    final methods = <Element, MethodDeclaration>{
      if (node.parent case ClassBody(:final members))
        for (final member in members)
          if (member is MethodDeclaration &&
              !member.isStatic &&
              !member.isGetter &&
              !member.isSetter)
            ?member.declaredFragment?.element: member,
    };
    _BuildWalk(methods, _found).walk(node);
  }

  /// Whether [node] is the method that builds a widget: the method named
  /// `build` of a class that extends Flutter's `Widget` or `State`, which
  /// returns a widget.
  static bool _isBuild(MethodDeclaration node) {
    if (node.name.lexeme != _build ||
        node.isStatic ||
        node.isGetter ||
        node.isSetter) {
      return false;
    }
    final method = node.declaredFragment?.element;
    final owner = method?.enclosingElement;
    return method != null &&
        owner is InterfaceElement &&
        _isWidget(method.returnType) &&
        (isOrExtendsFlutterClass(owner, 'Widget') ||
            isOrExtendsFlutterClass(owner, 'State'));
  }

  static const _build = 'build';
}

/// Walks what runs while one widget is built and notes each side effect in
/// it.
///
/// It leaves out each function that the build only passes on, and goes on
/// into each method of the class that is called on the object itself.
final class _BuildWalk extends RecursiveAstVisitor<void> {
  _BuildWalk(this._methods, this._found);

  /// The methods the class declares, by their elements.
  final Map<Element, MethodDeclaration> _methods;

  /// The place of each side effect, with its kind.
  final Map<SyntacticEntity, _SideEffect> _found;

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
    return _isWidget(returned) ||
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
      _found[node.methodName] = _SideEffect.setStateCalled;
    } else if (_startsFuture(node)) {
      _note(node, node.methodName, _SideEffect.futureStarted);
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
      _note(node, node.constructorName, _SideEffect.controllerCreated);
    } else if (_isFuture(type) &&
        !_constructorsOfDoneFutures.contains(node.constructorName.name?.name)) {
      _note(node, node.constructorName, _SideEffect.futureStarted);
    }
    super.visitInstanceCreationExpression(node);
  }

  @override
  void visitFunctionExpressionInvocation(FunctionExpressionInvocation node) {
    final function = node.function.unParenthesized;
    if (function is FunctionExpression) {
      final body = function.body;
      final keyword = body.keyword;
      if (body.isAsynchronous && !body.isGenerator && keyword != null) {
        _note(node, keyword, _SideEffect.futureStarted);
      }
    } else {
      // A call of a function that a variable, a field or a getter holds.
      final holder = switch (function) {
        SimpleIdentifier() => function,
        PrefixedIdentifier(:final identifier) => identifier,
        PropertyAccess(:final propertyName) => propertyName,
        _ => null,
      };
      final declared = switch (holder?.element?.baseElement) {
        GetterElement(returnType: FunctionType(:final returnType)) =>
          returnType,
        VariableElement(type: FunctionType(:final returnType)) => returnType,
        _ => null,
      };
      if (holder != null && _isFuture(declared)) {
        _note(node, holder, _SideEffect.futureStarted);
      }
    }
    super.visitFunctionExpressionInvocation(node);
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
  void _note(Expression value, SyntacticEntity place, _SideEffect kind) {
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
  bool _isLeftToCondition(Expression value, _SideEffect kind) {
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
    return kind == _SideEffect.futureStarted &&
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
      _isCalledUnderCondition || _isUnderCondition(node);

  /// Whether [node] stands under a condition in its method: inside an `if`,
  /// a conditional expression or a `switch`, or after an `if` statement that
  /// can leave its function.
  static bool _isUnderCondition(AstNode node) {
    var inner = node;
    for (
      var outer = node.parent;
      outer != null && outer is! MethodDeclaration;
      inner = outer, outer = outer.parent
    ) {
      final isBranch = switch (outer) {
        IfStatement(:final expression) ||
        IfElement(:final expression) => expression != inner,
        ConditionalExpression(:final condition) => condition != inner,
        SwitchStatement() => inner is SwitchMember,
        SwitchExpression() => inner is SwitchExpressionCase,
        _ => false,
      };
      if (isBranch) return true;
      if (outer is Block && _followsALeavingIf(outer, inner)) return true;
    }
    return false;
  }

  /// Whether [inner], a statement of [block], stands after an `if`
  /// statement of the block that can leave its function.
  static bool _followsALeavingIf(Block block, AstNode inner) => block.statements
      .takeWhile((statement) => statement != inner)
      .any((statement) => statement is IfStatement && _canLeave(statement));

  /// Whether [statement] holds a `return` or a `throw` of its function.
  static bool _canLeave(IfStatement statement) {
    final finder = _LeaveFinder();
    statement.accept(finder);
    return finder.found;
  }

  static const _stateClass = 'State';
  static const _setState = 'setState';
  static const _call = 'call';

  /// The classes of Flutter that are controllers.
  static const _flutterControllers = ['ChangeNotifier', 'AnimationController'];

  /// The named constructors of `Future` that give a future which is done
  /// and run nothing.
  static const _constructorsOfDoneFutures = {'value', 'error', 'syncValue'};
}

/// Finds out whether a part of a function holds a `return` or a `throw` of
/// that function: one that is in no function declared inside the part.
final class _LeaveFinder extends RecursiveAstVisitor<void> {
  /// Whether the part holds one.
  bool found = false;

  @override
  void visitReturnStatement(ReturnStatement node) {
    found = true;
  }

  @override
  void visitThrowExpression(ThrowExpression node) {
    found = true;
  }

  @override
  void visitFunctionExpression(FunctionExpression node) {}
}
