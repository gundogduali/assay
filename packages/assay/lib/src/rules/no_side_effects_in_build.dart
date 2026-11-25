import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/syntactic_entity.dart';
import 'package:analyzer/dart/ast/visitor.dart';
import 'package:analyzer/dart/element/element.dart';
import 'package:assay/src/rule_core/resolved_unit.dart';
import 'package:assay/src/rule_core/rule.dart';
import 'package:assay/src/rule_core/rule_parameters.dart';
import 'package:assay/src/rule_core/tier.dart';
import 'package:assay/src/rule_core/violation.dart';
import 'package:assay/src/rules/build_walk.dart';
import 'package:assay/src/rules/flutter_types.dart';
import 'package:assay/src/rules/side_effect.dart';

/// Reports each side effect that runs while a widget is built: a controller
/// that is created, a future that is started, a stream that is made for a
/// `StreamBuilder` and a `setState` call.
///
/// A widget is built by its `build` method: the method named `build` of a
/// class that extends Flutter's `Widget` or `State`, which returns a widget.
/// With it run, and are read with it:
///
/// - each function inside it that returns a widget, such as the builder
///   callback of a `Builder` or of a list, and each function literal that
///   is called where it stands;
/// - each method of the class that it calls on the object itself, directly
///   or through another one of them. Of a method that suspends at an
///   `await`, what stands before the first one runs with the build and the
///   rest does not.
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
/// A stream is made for a `StreamBuilder`, Flutter's or a widget that
/// extends it, when its `stream` argument is a call or a creation that is
/// not constant and gives a `Stream`: the builder then drops its
/// subscription and listens to the new stream at each build. A stream read
/// from a variable, a field or a getter can be the same each time and is
/// not reported, nor a call whose declaration returns a type parameter.
///
/// A `setState` call is one of the `setState` of Flutter's `State` on the
/// state itself.
///
/// A controller or a future, but not a stream given to a builder, is not
/// reported when a condition decides on it and nothing where it stands uses
/// it: it is assigned to a field or to a top-level variable, or it is a
/// future that nothing takes, and it stands under a condition. The condition is not read; it is taken to let the code
/// run once, or when something has changed. Under a condition is what
/// stands inside an `if`, a conditional expression or a `switch`, or after an
/// `if` statement that can leave its function, and what a method does that is
/// called there; an assignment with `??=` is its own condition. Where the
/// call of a method of the class is left to a condition in this way, so is
/// what the method returns, and so is all that an asynchronous method does:
/// that is the work of the future its call started. A `setState` call is
/// reported under any condition.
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
      'and again: building must not create a controller, start a future, '
      "make a stream for a 'StreamBuilder' or call 'setState'.";

  @override
  String get howToFix =>
      "Do it once, in 'initState' or in a callback such as the handler of a "
      'button, and let the build only read what it left.';

  @override
  List<Violation> violationsIn(ResolvedUnit unit, RuleParameters parameters) {
    final found = <SyntacticEntity, SideEffect>{};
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
  static Violation _violationOf(SideEffect sideEffect, Violation general) =>
      Violation(
        rule: general.rule,
        file: general.file,
        range: general.range,
        message: sideEffect.message,
        howToFix: sideEffect.howToFix,
      );
}

/// Finds every `build` method of a widget or of a State and walks what runs
/// with it.
final class _BuildMethodVisitor extends RecursiveAstVisitor<void> {
  _BuildMethodVisitor(this._found);

  final Map<SyntacticEntity, SideEffect> _found;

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
    BuildWalk(methods, _found).walk(node);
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
        isFlutterWidget(method.returnType) &&
        isWidgetOrStateClass(owner);
  }

  static const _build = 'build';
}
