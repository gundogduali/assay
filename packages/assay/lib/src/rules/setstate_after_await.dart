import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/visitor.dart';
import 'package:assay/src/rule_core/resolved_unit.dart';
import 'package:assay/src/rule_core/rule.dart';
import 'package:assay/src/rule_core/rule_parameters.dart';
import 'package:assay/src/rule_core/tier.dart';
import 'package:assay/src/rule_core/violation.dart';
import 'package:assay/src/rules/flutter_types.dart';
import 'package:assay/src/rules/gap_walk.dart';

/// Reports each `setState` call that can run after an asynchronous gap with
/// no `mounted` check between the gap and the call.
///
/// The call is one of the `setState` of Flutter's `State` on the state
/// itself: written bare, or on `this` or `super`. An asynchronous gap is an
/// `await`, or the wait of an `await for` loop for its next event. A
/// `mounted` check is a test of the `mounted` of Flutter's `State` or
/// `BuildContext` that the call can only be reached through when it was
/// true: the then-part of `if (mounted)`, what follows an
/// `if (!mounted) return;`, the right operand of `mounted &&`.
///
/// The rule follows the paths through one function, in the order the code
/// runs, and reports a call that at least one path reaches with a gap behind
/// it and no check since. A function declared inside another starts where it
/// is declared: after a gap of the function around it, it is after that gap
/// too. A gap inside it is not a gap of the function around it.
///
/// Each violation covers the word `setState` of the call.
final class SetstateAfterAwait extends Rule {
  /// Creates the rule.
  const SetstateAfterAwait();

  @override
  String get name => 'setstate_after_await';

  @override
  Tier get tier => Tier.blocking;

  @override
  RuleScope get scope => RuleScope.flutter;

  @override
  String get message =>
      "This 'setState' call follows an 'await' with no 'mounted' check in "
      'between, so it can run after the State has left the tree, where it '
      'throws.';

  @override
  String get howToFix =>
      "Return before the call when 'mounted' is false, or put the call "
      "inside 'if (mounted)'.";

  @override
  List<Violation> violationsIn(ResolvedUnit unit, RuleParameters parameters) {
    final calls = <MethodInvocation>{};
    unit.unit.accept(_SetStateCallCollector(calls));
    if (calls.isEmpty) return const [];
    final afterGap = <MethodInvocation>{};
    unit.unit.accept(_OutermostBodyVisitor(calls, afterGap));
    return [
      for (final call
          in afterGap.toList()..sort((a, b) => a.offset.compareTo(b.offset)))
        violationAt(unit, call.methodName),
    ];
  }
}

/// Collects every call of the `setState` of Flutter's `State` on the state
/// the call stands in: a call with no target, or on `this` or `super`.
final class _SetStateCallCollector extends RecursiveAstVisitor<void> {
  _SetStateCallCollector(this._calls);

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

/// Walks every function body that stands in no other function body, if one
/// of the collected calls is in it. The bodies inside it are walked with it.
final class _OutermostBodyVisitor extends RecursiveAstVisitor<void> {
  _OutermostBodyVisitor(this._calls, this._afterGap);

  final Set<MethodInvocation> _calls;
  final Set<MethodInvocation> _afterGap;

  @override
  void visitBlockFunctionBody(BlockFunctionBody node) => _walk(node);

  @override
  void visitExpressionFunctionBody(ExpressionFunctionBody node) => _walk(node);

  void _walk(FunctionBody body) {
    final holdsCall = _calls.any(
      (call) => call.offset >= body.offset && call.end <= body.end,
    );
    if (holdsCall) body.accept(GapWalk(_calls, _afterGap));
  }
}
