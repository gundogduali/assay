import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/token.dart';
import 'package:analyzer/dart/ast/visitor.dart';
import 'package:assay/src/metrics/function_syntax.dart';

/// The cyclomatic complexity of [function]: 1, plus one for each branch
/// point in its body and, for a constructor, in its initializers.
///
/// A branch point is an `if`, a loop, a `case` of a switch, a catch clause,
/// a conditional expression, and each `&&`, `||` and `??`. An `if` and a
/// `for` inside a collection literal count like the statements, and so does
/// each case of a switch expression. An `else`, a `default` and a case that
/// is only the wildcard `_` are the path that is left when every decision
/// has been made, and add nothing.
///
/// The branch points of a function declared inside [function] are that
/// function's own and are not counted here.
int cyclomaticComplexityOf(FunctionSyntax function) {
  final counter = _BranchPointCounter();
  for (final initializer in function.initializers) {
    initializer.accept(counter);
  }
  function.body.accept(counter);
  return 1 + counter.count;
}

final class _BranchPointCounter extends RecursiveAstVisitor<void> {
  int count = 0;

  @override
  void visitFunctionExpression(FunctionExpression node) {
    // A nested function has its own complexity.
  }

  @override
  void visitIfStatement(IfStatement node) {
    count++;
    super.visitIfStatement(node);
  }

  @override
  void visitIfElement(IfElement node) {
    count++;
    super.visitIfElement(node);
  }

  @override
  void visitForStatement(ForStatement node) {
    count++;
    super.visitForStatement(node);
  }

  @override
  void visitForElement(ForElement node) {
    count++;
    super.visitForElement(node);
  }

  @override
  void visitWhileStatement(WhileStatement node) {
    count++;
    super.visitWhileStatement(node);
  }

  @override
  void visitDoStatement(DoStatement node) {
    count++;
    super.visitDoStatement(node);
  }

  @override
  void visitSwitchCase(SwitchCase node) {
    count++;
    super.visitSwitchCase(node);
  }

  @override
  void visitSwitchPatternCase(SwitchPatternCase node) {
    if (!_matchesEverything(node.guardedPattern)) count++;
    super.visitSwitchPatternCase(node);
  }

  @override
  void visitSwitchExpressionCase(SwitchExpressionCase node) {
    if (!_matchesEverything(node.guardedPattern)) count++;
    super.visitSwitchExpressionCase(node);
  }

  @override
  void visitCatchClause(CatchClause node) {
    count++;
    super.visitCatchClause(node);
  }

  @override
  void visitConditionalExpression(ConditionalExpression node) {
    count++;
    super.visitConditionalExpression(node);
  }

  @override
  void visitBinaryExpression(BinaryExpression node) {
    if (_branching.contains(node.operator.type)) count++;
    super.visitBinaryExpression(node);
  }

  static const Set<TokenType> _branching = {
    TokenType.AMPERSAND_AMPERSAND,
    TokenType.BAR_BAR,
    TokenType.QUESTION_QUESTION,
  };

  /// Whether [guarded] is the wildcard `_` alone, with no type and no
  /// guard: the case that stands where a `default` would.
  static bool _matchesEverything(GuardedPattern guarded) {
    final pattern = guarded.pattern;
    return guarded.whenClause == null &&
        pattern is WildcardPattern &&
        pattern.type == null;
  }
}
