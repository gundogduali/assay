import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/visitor.dart';
import 'package:assay/src/rule_core/resolved_unit.dart';
import 'package:assay/src/rule_core/rule.dart';
import 'package:assay/src/rule_core/rule_parameters.dart';
import 'package:assay/src/rule_core/tier.dart';
import 'package:assay/src/rule_core/violation.dart';
import 'package:assay/src/rules/side_effect_forms.dart';
import 'package:assay/src/rules/value_text.dart';

/// Reports a future or a stream made text: `'Total: ${stream}'` or
/// `load().toString()`. The text of either is `Instance of 'Future<int>'`,
/// never the value it gives, which an `await` or a `listen` would have.
///
/// The value is a `Future` or a `Stream` of `dart:async`, a subtype of one
/// of them, or one of them that may be `null`; a value of the type
/// `dynamic` or `FutureOr` is not reported.
///
/// A future interpolated inside a function body is left to the SDK's lints
/// of unawaited and discarded futures, which report it there; outside one,
/// in the initializer of a field or of a variable of the library, and a
/// stream anywhere, are reported. A violation covers the interpolated value
/// or the call of `toString`.
final class StringifiedAsyncValue extends Rule {
  /// Creates the rule.
  const StringifiedAsyncValue();

  @override
  String get name => 'stringified_async_value';

  @override
  Tier get tier => Tier.advisory;

  @override
  RuleScope get scope => RuleScope.dart;

  @override
  String get message =>
      "A future or a stream made text reads \"Instance of 'Future'\" and "
      'not the value it gives.';

  @override
  String get howToFix =>
      'Await the future, or listen to the stream, and make text of the '
      'value it gives.';

  @override
  List<Violation> violationsIn(ResolvedUnit unit, RuleParameters parameters) {
    final found = <Expression>[];
    unit.unit.accept(_AsyncText(found));
    return [for (final expression in found) violationAt(unit, expression)];
  }
}

/// Whether the rule reports the interpolation [node]: it makes text of a
/// stream, or of a future outside a function body.
bool interpolatesAsyncValue(InterpolationExpression node) {
  final type = node.expression.staticType;
  if (!isFutureOrStream(type)) return false;
  return !isOrImplementsFuture(type) ||
      node.thisOrAncestorOfType<FunctionBody>() == null;
}

/// Whether [node] calls `toString` of a future or a stream.
bool callsToStringOfAsyncValue(MethodInvocation node) =>
    node.methodName.name == 'toString' &&
    node.argumentList.arguments.isEmpty &&
    isFutureOrStream(node.realTarget?.staticType);

/// Collects each future or stream made text.
final class _AsyncText extends RecursiveAstVisitor<void> {
  _AsyncText(this._found);

  final List<Expression> _found;

  @override
  void visitInterpolationExpression(InterpolationExpression node) {
    if (interpolatesAsyncValue(node)) _found.add(node.expression);
    super.visitInterpolationExpression(node);
  }

  @override
  void visitMethodInvocation(MethodInvocation node) {
    if (callsToStringOfAsyncValue(node)) _found.add(node);
    super.visitMethodInvocation(node);
  }
}
