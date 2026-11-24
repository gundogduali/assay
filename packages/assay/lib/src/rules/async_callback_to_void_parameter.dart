import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/visitor.dart';
import 'package:analyzer/dart/element/element.dart';
import 'package:analyzer/dart/element/type.dart';
import 'package:assay/src/configuration/configuration.dart';
import 'package:assay/src/rule_core/resolved_unit.dart';
import 'package:assay/src/rule_core/rule.dart';
import 'package:assay/src/rule_core/rule_parameters.dart';
import 'package:assay/src/rule_core/tier.dart';
import 'package:assay/src/rule_core/violation.dart';
import 'package:assay/src/rules/flutter_types.dart';

/// Reports an `async` closure given where a function that returns `void`
/// is asked for, and that can fail outside a `try`:
/// `timer = Timer(delay, () async { await save(); })`.
///
/// Whoever calls a `void` callback does not wait for its future and does
/// not see it fail: a failure of the `await` becomes an uncaught error of
/// the zone, and the caller goes on as if the work were done. A closure
/// whose every `await` and `await for` is inside a `try` with a `catch`
/// clause handles its own failures and is not reported, and neither is a
/// closure with no `await`.
///
/// A closure given to the constructor of a Flutter widget, such as the
/// `onPressed` of a button, and one given to `forEach` are left alone: a
/// widget calls its callbacks so by design, and the closure of a `forEach`
/// is the form of a loop. A parameter whose function returns a `Future`,
/// `FutureOr` or `dynamic` waits for the closure, or may, and is not
/// reported. A violation covers the closure's parameters and its `async`.
final class AsyncCallbackToVoidParameter extends Rule {
  /// Creates the rule.
  const AsyncCallbackToVoidParameter();

  @override
  String get name => 'async_callback_to_void_parameter';

  @override
  Tier get tier => Tier.advisory;

  @override
  RuleScope get scope => RuleScope.dart;

  @override
  Preset get lowestPreset => Preset.strict;

  @override
  String get message =>
      'Nothing awaits this async closure, so a failure of its await outside '
      'a try is an uncaught error and the caller goes on as if the work were '
      'done.';

  @override
  String get howToFix =>
      "Catch the closure's failures inside it with try and catch, or pass a "
      'closure that is not async and starts the work with unawaited.';

  @override
  List<Violation> violationsIn(ResolvedUnit unit, RuleParameters parameters) {
    final closures = <FunctionExpression>[];
    unit.unit.accept(_UnawaitedCallbacks(closures));
    return [
      for (final closure in closures)
        violationBetween(
          unit,
          closure.parameters ?? closure.body,
          closure.body.keyword ?? closure.body,
        ),
    ];
  }
}

/// Collects each `async` closure given for a `void` callback that can fail
/// outside a `try`.
final class _UnawaitedCallbacks extends RecursiveAstVisitor<void> {
  _UnawaitedCallbacks(this._closures);

  final List<FunctionExpression> _closures;

  @override
  void visitFunctionExpression(FunctionExpression node) {
    final body = node.body;
    if (body.isAsynchronous &&
        !body.isGenerator &&
        _returnsVoid(_parameterOf(node)?.type) &&
        !_isExempt(node) &&
        _UncaughtAwait.isIn(body)) {
      _closures.add(node);
    }
    super.visitFunctionExpression(node);
  }

  /// The parameter that [argument] is given for, also by name.
  static FormalParameterElement? _parameterOf(Expression argument) {
    final parent = argument.parent;
    return parent is NamedArgument
        ? parent.correspondingParameter
        : argument.correspondingParameter;
  }

  static bool _returnsVoid(DartType? type) =>
      type is FunctionType && type.returnType is VoidType;

  /// Whether [closure] is given to the constructor of a Flutter widget or
  /// to `forEach`.
  static bool _isExempt(FunctionExpression closure) {
    final call = closure.thisOrAncestorOfType<ArgumentList>()?.parent;
    return switch (call) {
      InstanceCreationExpression(:final staticType) => isFlutterWidget(
        staticType,
      ),
      MethodInvocation(:final methodName) => methodName.name == 'forEach',
      _ => false,
    };
  }
}

/// Finds an `await` or an `await for` of a function body outside every
/// `try` that has a `catch` clause, and outside the closures in the body.
final class _UncaughtAwait extends RecursiveAstVisitor<void> {
  bool _found = false;

  /// Whether [body] has an `await` that no `catch` of it catches.
  static bool isIn(FunctionBody body) {
    final finder = _UncaughtAwait();
    body.visitChildren(finder);
    return finder._found;
  }

  @override
  void visitFunctionExpression(FunctionExpression node) {}

  @override
  void visitFunctionDeclarationStatement(FunctionDeclarationStatement node) {}

  @override
  void visitTryStatement(TryStatement node) {
    if (node.catchClauses.isEmpty) node.body.accept(this);
    for (final clause in node.catchClauses) {
      clause.accept(this);
    }
    node.finallyBlock?.accept(this);
  }

  @override
  void visitAwaitExpression(AwaitExpression node) {
    _found = true;
  }

  @override
  void visitForStatement(ForStatement node) {
    if (node.awaitKeyword != null) _found = true;
    super.visitForStatement(node);
  }

  @override
  void visitForElement(ForElement node) {
    if (node.awaitKeyword != null) _found = true;
    super.visitForElement(node);
  }
}
