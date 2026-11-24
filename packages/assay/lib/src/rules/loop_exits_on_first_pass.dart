import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/visitor.dart';
import 'package:assay/src/configuration/configuration.dart';
import 'package:assay/src/rule_core/resolved_unit.dart';
import 'package:assay/src/rule_core/rule.dart';
import 'package:assay/src/rule_core/rule_parameters.dart';
import 'package:assay/src/rule_core/tier.dart';
import 'package:assay/src/rule_core/violation.dart';
import 'package:assay/src/rules/local_flow.dart';

/// Reports a loop whose body leaves it on every pass: a statement of the
/// body itself, not one under a condition, is a `break`, a `return`, a
/// `throw`, a `rethrow` or a `continue` of an outer loop, and nothing
/// before it starts the next pass. The loop then runs its body once at
/// most, and reads as if it ran it for each element.
///
/// A `continue` of the loop before the leaving statement, under a
/// condition or not, lets the loop go on, and the loop is not reported.
/// Neither is:
///
/// - a `do` loop, nor a `while (true)` or a `for (;;)` loop, which are
///   written to be left from inside;
/// - a `for` loop with an update, which the analyzer already reports as
///   dead code;
/// - a `for`-`in` loop that takes its first element on purpose: it leaves
///   by a `break` or a `return`, no statement of the body before that is
///   an `if` or a `switch`, and the body uses the loop's variable, as in
///   `for (final item in items) return item.name;` or
///   `for (final app in apps) { app.children.add(entry); break; }`. A
///   body that tests something before it leaves, as in
///   `for (final item in items) { if (item.isValid) return true; return
///   false; }`, reads as a test of each element, and is reported.
///
/// A violation covers the leaving statement.
final class LoopExitsOnFirstPass extends Rule {
  /// Creates the rule.
  const LoopExitsOnFirstPass();

  @override
  String get name => 'loop_exits_on_first_pass';

  @override
  Tier get tier => Tier.advisory;

  @override
  RuleScope get scope => RuleScope.dart;

  @override
  Preset get lowestPreset => Preset.recommended;

  @override
  String get message =>
      'This statement leaves the loop on its first pass, so the loop runs '
      'its body once at most.';

  @override
  String get howToFix =>
      'Put the statement under the condition it was meant for, or replace '
      'the loop with an if.';

  @override
  List<Violation> violationsIn(ResolvedUnit unit, RuleParameters parameters) {
    final exits = <Statement>[];
    unit.unit.accept(_FirstPassExits(exits));
    return [for (final exit in exits) violationAt(unit, exit)];
  }
}

/// Collects the statement that leaves each loop on its first pass.
final class _FirstPassExits extends RecursiveAstVisitor<void> {
  _FirstPassExits(this._exits);

  final List<Statement> _exits;

  @override
  void visitForStatement(ForStatement node) {
    if (_isJudged(node)) _add(node, node.body);
    super.visitForStatement(node);
  }

  @override
  void visitWhileStatement(WhileStatement node) {
    if (!_isLiteralTrue(node.condition)) _add(node, node.body);
    super.visitWhileStatement(node);
  }

  void _add(Statement loop, Statement body) {
    final statements = body is Block ? body.statements : [body];
    for (final (index, statement) in statements.indexed) {
      if (continuesLoop(statement, loop)) return;
      if (_leaves(statement, loop)) {
        final pass = statements.take(index + 1).toList();
        if (!_takesFirst(loop, pass)) _exits.add(statement);
        return;
      }
    }
  }

  static bool _isJudged(ForStatement loop) => switch (loop.forLoopParts) {
    ForEachParts() => true,
    ForParts(:final condition?, :final updaters) =>
      updaters.isEmpty && !_isLiteralTrue(condition),
    _ => false,
  };

  static bool _isLiteralTrue(Expression condition) =>
      switch (condition.unParenthesized) {
        BooleanLiteral(value: true) => true,
        _ => false,
      };

  /// Whether [statement] leaves [loop] whenever it runs.
  static bool _leaves(Statement statement, Statement loop) =>
      switch (statement) {
        BreakStatement() || ReturnStatement() => true,
        ContinueStatement(:final target) => !identical(target, loop),
        ExpressionStatement(:final expression) =>
          expression is ThrowExpression || expression is RethrowExpression,
        _ => false,
      };

  /// Whether [loop] is a `for`-`in` loop whose first pass, [pass], tests
  /// nothing on its own level, uses the loop's variable and ends in a
  /// `break` or a `return`.
  static bool _takesFirst(Statement loop, List<Statement> pass) {
    if (loop is! ForStatement) return false;
    final variable = switch (loop.forLoopParts) {
      ForEachPartsWithDeclaration(:final loopVariable) =>
        loopVariable.declaredFragment?.element,
      ForEachPartsWithIdentifier(:final identifier) => identifier.element,
      _ => null,
    };
    final exit = pass.last;
    if (variable == null ||
        exit is! BreakStatement && exit is! ReturnStatement) {
      return false;
    }
    final runsStraight = pass
        .take(pass.length - 1)
        .every(
          (statement) =>
              statement is! IfStatement && statement is! SwitchStatement,
        );
    return runsStraight &&
        pass.any((statement) => mentions(statement, variable.baseElement));
  }
}
