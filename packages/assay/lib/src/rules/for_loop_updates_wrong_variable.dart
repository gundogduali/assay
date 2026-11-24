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
import 'package:assay/src/rules/local_flow.dart';
import 'package:assay/src/rules/repeatable.dart';

/// Reports a `for` loop whose update changes none of the variables that
/// its condition tests: `for (var i = 0; i < n; j++)`. Nothing else in the
/// loop changes them either, so the condition gives the same answer on
/// every pass and a loop that starts never ends.
///
/// A loop is reported only where that is certain:
///
/// - its condition is made of local variables and parameters, literals,
///   constants, final fields, the operators of the core library and the
///   members of it that only read, such as `length`, and it tests at least
///   one local variable or parameter;
/// - every update assigns, increments or decrements a local variable or a
///   parameter with a value of the same kind, and none of them is one the
///   condition tests;
/// - neither the body nor the update nor a closure anywhere in the
///   function writes a variable the condition tests, and a tested variable
///   that holds an object which can change, such as a list whose `length`
///   the condition reads, is not mentioned in the body or the update at
///   all;
/// - the body holds no `break`, `continue`, `return`, `throw`, `rethrow`
///   or `yield`, through which the loop could still end or pause.
///
/// A violation covers the update.
final class ForLoopUpdatesWrongVariable extends Rule {
  /// Creates the rule.
  const ForLoopUpdatesWrongVariable();

  @override
  String get name => 'for_loop_updates_wrong_variable';

  @override
  Tier get tier => Tier.blocking;

  @override
  RuleScope get scope => RuleScope.dart;

  @override
  Preset get lowestPreset => Preset.recommended;

  @override
  String get message =>
      'The update of this for loop changes none of the variables its '
      'condition tests, so the condition never changes and the loop never '
      'ends.';

  @override
  String get howToFix =>
      'Update the variable that the condition tests, or test the one that '
      'the update changes.';

  @override
  List<Violation> violationsIn(ResolvedUnit unit, RuleParameters parameters) {
    final loops = <ForStatement>[];
    unit.unit.accept(_EndlessLoops(loops));
    return [
      for (final loop in loops)
        if (loop.forLoopParts case final ForParts parts)
          violationBetween(unit, parts.updaters.first, parts.updaters.last),
    ];
  }
}

/// Collects each `for` loop whose update misses what its condition tests.
final class _EndlessLoops extends RecursiveAstVisitor<void> {
  _EndlessLoops(this._loops);

  final List<ForStatement> _loops;

  @override
  void visitForStatement(ForStatement node) {
    if (node.forLoopParts case final ForParts parts
        when _isEndless(node, parts)) {
      _loops.add(node);
    }
    super.visitForStatement(node);
  }

  static bool _isEndless(ForStatement loop, ForParts parts) {
    final condition = parts.condition;
    if (condition == null || parts.updaters.isEmpty) return false;
    if (!isRepeatable(condition)) return false;
    final tested = localsMentionedIn(condition);
    if (tested.isEmpty) return false;
    final updated = <Element>{};
    for (final update in parts.updaters) {
      final written = _localUpdatedBy(update);
      if (written == null) return false;
      updated.add(written);
    }
    return !updated.any(tested.contains) &&
        !_mayChange(loop, parts, tested) &&
        !holdsJump(loop.body) &&
        !_yields(loop.body);
  }

  /// The local variable or the parameter that [update] alone writes, or
  /// `null` where it does more or something else.
  static Element? _localUpdatedBy(Expression update) =>
      switch (update.unParenthesized) {
        AssignmentExpression(:final leftHandSide, :final rightHandSide)
            when isRepeatable(rightHandSide) =>
          localNamedBy(leftHandSide),
        PostfixExpression(:final operand, :final operator)
            when operator.type.isIncrementOperator =>
          localNamedBy(operand),
        PrefixExpression(:final operand, :final operator)
            when operator.type.isIncrementOperator =>
          localNamedBy(operand),
        _ => null,
      };

  /// Whether a variable in [tested] may change while the loop runs.
  static bool _mayChange(
    ForStatement loop,
    ForParts parts,
    Set<Element> tested,
  ) {
    final written = {
      ...localsWrittenIn(loop.body),
      if (parts.condition case final condition?) ...localsWrittenIn(condition),
      for (final update in parts.updaters) ...localsWrittenIn(update),
    };
    if (tested.any(written.contains)) return true;
    final function = enclosingBodyOf(loop);
    if (function != null && tested.any((v) => isCapturedIn(function, v))) {
      return true;
    }
    final mentioned = {
      ...localsMentionedIn(loop.body),
      for (final update in parts.updaters) ...localsMentionedIn(update),
    };
    return tested.any((v) => mentioned.contains(v) && !_holdsValue(v));
  }

  /// Whether [variable] holds a value that cannot change: a number, a
  /// boolean or a string.
  static bool _holdsValue(Element variable) {
    final type = switch (variable) {
      VariableElement(:final type) => type,
      _ => null,
    };
    return type is InterfaceType &&
        (type.isDartCoreInt ||
            type.isDartCoreDouble ||
            type.isDartCoreNum ||
            type.isDartCoreBool ||
            type.isDartCoreString);
  }

  static bool _yields(Statement body) {
    final found = _YieldFinder();
    body.accept(found);
    return found.found;
  }
}

/// Finds a `yield` outside of closures.
final class _YieldFinder extends RecursiveAstVisitor<void> {
  bool found = false;

  @override
  void visitYieldStatement(YieldStatement node) => found = true;

  @override
  void visitFunctionExpression(FunctionExpression node) {}
}
