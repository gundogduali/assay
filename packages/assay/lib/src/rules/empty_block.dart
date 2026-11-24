import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/visitor.dart';
import 'package:analyzer/dart/element/element.dart';
import 'package:assay/src/configuration/configuration.dart';
import 'package:assay/src/rule_core/resolved_unit.dart';
import 'package:assay/src/rule_core/rule.dart';
import 'package:assay/src/rule_core/rule_parameters.dart';
import 'package:assay/src/rule_core/tier.dart';
import 'package:assay/src/rule_core/violation.dart';
import 'package:assay/src/rules/local_flow.dart';
import 'package:assay/src/rules/repeatable.dart';

/// Reports a block of a statement that holds nothing, not even a comment:
/// `if (ready) {}`, `else {}`, `for (final item in items) {}`, `try {}`,
/// `finally {}` or a block that stands alone. Either the code meant for it
/// is missing, or the statement does nothing and can go.
///
/// A block with a comment in it says why it is empty, and is not
/// reported. Neither are the blocks that other rules judge: a function
/// body, which `no_placeholder_implementation` and the SDK's lint of empty
/// constructor bodies own, and a catch clause, which
/// `avoid_swallowed_errors` and the SDK's lint of empty catch clauses own.
/// The first branch of an `if` that has an `else` is not reported either:
/// in a chain that tells cases apart, as in
/// `if (kind is Library) {} else if (kind is Part) {…} else {…}`, it says
/// that one case needs nothing. An `if` whose branches are both empty is
/// left to `no_equal_branches`.
///
/// An empty loop body is reported only where the loop can do nothing at
/// all. A `while` or a `do` loop whose condition may call code polls it,
/// and is not reported; nor is an `await for`, which drains a stream, a
/// `for`-`in` over a value that may run code to give its elements, or a
/// `for` loop that calls code in its condition or updates a variable it
/// does not declare itself, which moves that variable on, as a search
/// loop does.
///
/// A violation covers the block.
final class EmptyBlock extends Rule {
  /// Creates the rule.
  const EmptyBlock();

  @override
  String get name => 'empty_block';

  @override
  Tier get tier => Tier.advisory;

  @override
  RuleScope get scope => RuleScope.dart;

  @override
  Preset get lowestPreset => Preset.strict;

  @override
  String get message =>
      'This block is empty, so the statement it belongs to does nothing '
      'here.';

  @override
  String get howToFix =>
      'Write the code that belongs in it, delete the statement, or say in a '
      'comment in the block why it stays empty.';

  @override
  List<Violation> violationsIn(ResolvedUnit unit, RuleParameters parameters) {
    final blocks = <Block>[];
    unit.unit.accept(_EmptyBlocks(blocks));
    return [for (final block in blocks) violationAt(unit, block)];
  }
}

/// Collects each empty block that the rule judges.
final class _EmptyBlocks extends RecursiveAstVisitor<void> {
  _EmptyBlocks(this._blocks);

  final List<Block> _blocks;

  @override
  void visitBlock(Block node) {
    if (node.statements.isEmpty &&
        node.rightBracket.precedingComments == null &&
        _isJudged(node)) {
      _blocks.add(node);
    }
    super.visitBlock(node);
  }

  static bool _isJudged(Block block) => switch (block.parent) {
    final IfStatement statement => _isJudgedBranch(statement, block),
    WhileStatement(:final condition) => isRepeatable(condition),
    DoStatement(:final condition) => isRepeatable(condition),
    final ForStatement loop => _doesNothing(loop),
    TryStatement(:final body, :final finallyBlock) =>
      identical(body, block) || identical(finallyBlock, block),
    Block() => true,
    _ => false,
  };

  /// Whether [block], a branch of [statement], is judged: an `else`
  /// beside a first branch that is not empty, or a first branch without
  /// an `else`.
  static bool _isJudgedBranch(IfStatement statement, Block block) {
    final otherwise = statement.elseStatement;
    if (identical(otherwise, block)) return !_isEmpty(statement.thenStatement);
    return otherwise == null;
  }

  static bool _isEmpty(Statement statement) =>
      statement is Block &&
      statement.statements.isEmpty &&
      statement.rightBracket.precedingComments == null;

  /// Whether [loop], whose body is empty, does nothing at all.
  static bool _doesNothing(ForStatement loop) => switch (loop.forLoopParts) {
    ForEachParts(:final iterable) =>
      loop.awaitKeyword == null && isRepeatable(iterable),
    final ForPartsWithDeclarations parts => _countsOnlyItsOwn(parts),
    _ => false,
  };

  /// Whether the loop of [parts] calls no code in its condition and only
  /// updates the variables it declares.
  static bool _countsOnlyItsOwn(ForPartsWithDeclarations parts) {
    final own = <Element>{
      for (final declared in parts.variables.variables)
        ?declared.declaredFragment?.element.baseElement,
    };
    final updated = {
      for (final update in parts.updaters) ...localsWrittenIn(update),
    };
    final condition = parts.condition;
    return (condition == null || isRepeatable(condition)) &&
        updated.every(own.contains) &&
        parts.updaters.every(_writesOnlyLocals);
  }

  /// Whether [update] does nothing but write local variables.
  static bool _writesOnlyLocals(Expression update) =>
      switch (update.unParenthesized) {
        AssignmentExpression(:final leftHandSide, :final rightHandSide) =>
          localNamedBy(leftHandSide) != null && isRepeatable(rightHandSide),
        PostfixExpression(:final operand) ||
        PrefixExpression(:final operand) => localNamedBy(operand) != null,
        _ => false,
      };
}
