/// The `setState` calls that `setstate_after_await` looks at, and those of
/// them that it reports in one function body: what the rule and its fix
/// share.
library;

import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/visitor.dart';
import 'package:assay/src/rules/flutter_types.dart';
import 'package:assay/src/rules/gap_walk.dart';

/// Collects every call of the `setState` of Flutter's `State` on the state
/// the call stands in: a call with no target, or on `this` or `super`.
final class SetStateCallCollector extends RecursiveAstVisitor<void> {
  /// Creates the collector that adds the calls it finds to the given set.
  SetStateCallCollector(this._calls);

  final Set<MethodInvocation> _calls;

  @override
  void visitMethodInvocation(MethodInvocation node) {
    super.visitMethodInvocation(node);
    final onItself = switch (node.realTarget?.unParenthesized) {
      null || ThisExpression() || SuperExpression() => true,
      _ => false,
    };
    if (onItself &&
        isFlutterMember(
          node.methodName.element,
          of: _stateClass,
          named: _setState,
        )) {
      _calls.add(node);
    }
  }

  static const _stateClass = 'State';
  static const _setState = 'setState';
}

/// The `setState` calls in [body] that `setstate_after_await` reports, in source order:
/// [body] is a function body that stands in no other function body.
///
/// With [checkedBefore], they are the calls the rule would report if an
/// `if (!mounted) return;` stood directly before each of those statements,
/// as the fix of the rule adds it.
List<MethodInvocation> setStateCallsAfterGap(
  FunctionBody body, {
  Set<Statement> checkedBefore = const {},
}) {
  final calls = <MethodInvocation>{};
  body.accept(SetStateCallCollector(calls));
  if (calls.isEmpty) return const [];
  final afterGap = <MethodInvocation>{};
  body.accept(GapWalk(calls, afterGap, checkedBefore: checkedBefore));
  return afterGap.toList()..sort((a, b) => a.offset.compareTo(b.offset));
}
