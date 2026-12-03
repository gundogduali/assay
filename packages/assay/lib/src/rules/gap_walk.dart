import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/visitor.dart';
import 'package:assay/src/rules/gap_conditions.dart';

/// Walks one function body in the order its code runs and notes each of the
/// collected calls that is reached with an open gap.
///
/// A statement that repeats or is walked on two kinds of paths is walked
/// more than once; a call is noted when any of the walks reaches it with an
/// open gap.
final class GapWalk extends ConditionWalk {
  /// Creates the walk of one function body. Of the given calls it notes,
  /// in the given set, each that it reaches with an open gap.
  ///
  /// Directly before each statement of [checkedBefore] the walk takes a
  /// `mounted` check to be made, as an `if (!mounted) return;` there makes
  /// it: so a fix can find out what a check it would add closes.
  GapWalk(
    this._calls,
    this._afterGap, {
    Set<Statement> checkedBefore = const {},
  }) : _checkedBefore = checkedBefore;

  final Set<MethodInvocation> _calls;
  final Set<MethodInvocation> _afterGap;
  final Set<Statement> _checkedBefore;

  /// What is known where a `break` leaves each statement.
  final Map<AstNode, Gap> _leaving = {};

  /// What is known where a `continue` starts the next round of each loop.
  final Map<AstNode, Gap> _continuing = {};

  @override
  void visitMethodInvocation(MethodInvocation node) {
    super.visitMethodInvocation(node);
    if (gap == Gap.open && _calls.contains(node)) _afterGap.add(node);
  }

  @override
  void visitAwaitExpression(AwaitExpression node) {
    super.visitAwaitExpression(node);
    gap = gap.suspended;
  }

  @override
  void visitFunctionExpression(FunctionExpression node) {
    // The function runs when it is called, which is not before it is
    // declared: it starts with the gap of this point behind it. What it
    // does when it runs does not suspend the function around it.
    final around = gap;
    if (around == Gap.unreachable) return;
    node.body.accept(this);
    gap = around;
  }

  @override
  void visitAssertStatement(AssertStatement node) {
    // An assert does not run in a release build: it is no check, and what
    // it awaits is no gap there.
  }

  @override
  void visitAssertInitializer(AssertInitializer node) {}

  @override
  void visitBlock(Block node) => _walkStatements(node.statements);

  /// Walks [statements], one after another, with a check before each of
  /// those it is to take one to be made before.
  void _walkStatements(NodeList<Statement> statements) {
    for (final statement in statements) {
      if (_checkedBefore.contains(statement)) gap = gap.checked;
      statement.accept(this);
    }
  }

  @override
  void visitWhileStatement(WhileStatement node) {
    var after = Gap.unreachable;
    _walkRounds(() {
      final (:whenTrue, :whenFalse) = walkCondition(node.condition);
      after = after.meeting(whenFalse);
      gap = whenTrue;
      node.body.accept(this);
      gap = gap.meeting(_taken(_continuing, node));
    });
    gap = after.meeting(_taken(_leaving, node));
  }

  @override
  void visitDoStatement(DoStatement node) {
    var after = Gap.unreachable;
    _walkRounds(() {
      node.body.accept(this);
      gap = gap.meeting(_taken(_continuing, node));
      final (:whenTrue, :whenFalse) = walkCondition(node.condition);
      after = after.meeting(whenFalse);
      gap = whenTrue;
    });
    gap = after.meeting(_taken(_leaving, node));
  }

  @override
  void visitForStatement(ForStatement node) => _walkFor(
    node,
    node.forLoopParts,
    node.body,
    isAwaited: node.awaitKeyword != null,
  );

  @override
  void visitForElement(ForElement node) => _walkFor(
    node,
    node.forLoopParts,
    node.body,
    isAwaited: node.awaitKeyword != null,
  );

  /// Walks the loop [loop] with the given parts. A `for` statement and a
  /// collection `for` have the same parts.
  void _walkFor(
    AstNode loop,
    ForLoopParts parts,
    AstNode body, {
    required bool isAwaited,
  }) {
    var after = Gap.unreachable;
    switch (parts) {
      case ForEachParts(:final iterable):
        iterable.accept(this);
        // An `await for` waits for each event, and for the end of the
        // stream.
        if (isAwaited) gap = gap.suspended;
        _walkRounds(() {
          after = after.meeting(gap);
          body.accept(this);
          gap = gap.meeting(_taken(_continuing, loop));
          if (isAwaited) gap = gap.suspended;
        });
        after = after.meeting(gap);
      case ForParts(:final condition, :final updaters):
        switch (parts) {
          case ForPartsWithDeclarations(:final variables):
            variables.accept(this);
          case ForPartsWithExpression(:final initialization):
            initialization?.accept(this);
          case ForPartsWithPattern(:final variables):
            variables.accept(this);
        }
        _walkRounds(() {
          if (condition != null) {
            final (:whenTrue, :whenFalse) = walkCondition(condition);
            after = after.meeting(whenFalse);
            gap = whenTrue;
          }
          body.accept(this);
          gap = gap.meeting(_taken(_continuing, loop));
          updaters.accept(this);
        });
    }
    gap = after.meeting(_taken(_leaving, loop));
  }

  /// Walks the rounds of a loop: [round] walks one round from where the walk
  /// stands and leaves the walk at its end. A later round starts with what
  /// the rounds before it left behind, so the round is walked again until
  /// that adds nothing to what a round starts with.
  void _walkRounds(void Function() round) {
    var start = gap;
    while (true) {
      gap = start;
      round();
      final next = start.meeting(gap);
      if (next == start) return;
      start = next;
    }
  }

  @override
  void visitSwitchStatement(SwitchStatement node) {
    node.expression.accept(this);
    final before = gap;
    var after = Gap.unreachable;
    var hasDefault = false;
    for (final member in node.members) {
      gap = before;
      switch (member) {
        case SwitchDefault():
          hasDefault = true;
        case SwitchCase(:final expression):
          expression.accept(this);
        case SwitchPatternCase(:final guardedPattern):
          final guard = guardedPattern.whenClause?.expression;
          if (guard != null) gap = walkCondition(guard).whenTrue;
      }
      // A case with no statements shares those of the case after it.
      if (member.statements.isEmpty && member != node.members.last) continue;
      _walkStatements(member.statements);
      after = after.meeting(gap);
    }
    // Without a default, no case may match.
    if (!hasDefault) after = after.meeting(before);
    gap = after.meeting(_taken(_leaving, node));
  }

  @override
  void visitSwitchExpression(SwitchExpression node) {
    node.expression.accept(this);
    final before = gap;
    var after = Gap.unreachable;
    for (final switchCase in node.cases) {
      gap = before;
      final guard = switchCase.guardedPattern.whenClause?.expression;
      if (guard != null) gap = walkCondition(guard).whenTrue;
      switchCase.expression.accept(this);
      after = after.meeting(gap);
    }
    gap = after;
  }

  @override
  void visitTryStatement(TryStatement node) {
    final before = gap;
    node.body.accept(this);
    var completed = gap;
    final caught = _interrupted(before, node.body);
    var interrupted = caught;
    for (final clause in node.catchClauses) {
      gap = caught;
      clause.body.accept(this);
      completed = completed.meeting(gap);
      interrupted = interrupted.meeting(_interrupted(caught, clause.body));
    }
    final finallyBlock = node.finallyBlock;
    if (finallyBlock != null) {
      // The block also runs when an error, a return or a jump leaves the
      // statement at any point. What follows the statement is reached only
      // when the statement completed.
      gap = interrupted;
      finallyBlock.accept(this);
      gap = completed;
      finallyBlock.accept(this);
    } else {
      gap = completed;
    }
  }

  /// What is known where [part], which is entered in the state [before], is
  /// left at any point of it: by an error, a return or a jump. A gap in the
  /// part is then behind, and a check that follows the gap may not have been
  /// reached.
  static Gap _interrupted(Gap before, AstNode part) {
    final finder = _SuspensionFinder();
    part.accept(finder);
    return finder.found ? before.suspended : before;
  }

  @override
  void visitLabeledStatement(LabeledStatement node) {
    super.visitLabeledStatement(node);
    gap = gap
        .meeting(_taken(_leaving, node))
        .meeting(_taken(_leaving, node.statement));
  }

  @override
  void visitReturnStatement(ReturnStatement node) {
    super.visitReturnStatement(node);
    gap = Gap.unreachable;
  }

  @override
  void visitThrowExpression(ThrowExpression node) {
    super.visitThrowExpression(node);
    gap = Gap.unreachable;
  }

  @override
  void visitRethrowExpression(RethrowExpression node) {
    gap = Gap.unreachable;
  }

  @override
  void visitBreakStatement(BreakStatement node) => _jump(_leaving, node.target);

  @override
  void visitContinueStatement(ContinueStatement node) =>
      _jump(_continuing, node.target);

  /// Carries what is known here to [target], the statement a `break` or a
  /// `continue` goes to. Nothing after the jump is reached from it.
  void _jump(Map<AstNode, Gap> jumps, AstNode? target) {
    if (target != null) {
      jumps[target] = gap.meeting(jumps[target] ?? Gap.unreachable);
    }
    gap = Gap.unreachable;
  }

  /// What the jumps to [target] carried there, taken from [jumps].
  static Gap _taken(Map<AstNode, Gap> jumps, AstNode target) =>
      jumps.remove(target) ?? Gap.unreachable;
}

/// Finds out whether a part of a function holds an asynchronous gap of that
/// function: an `await` or an `await for` that is in no function declared
/// inside the part.
final class _SuspensionFinder extends RecursiveAstVisitor<void> {
  /// Whether the part holds a gap.
  bool found = false;

  @override
  void visitAwaitExpression(AwaitExpression node) {
    found = true;
  }

  @override
  void visitForStatement(ForStatement node) {
    if (node.awaitKeyword != null) found = true;
    super.visitForStatement(node);
  }

  @override
  void visitForElement(ForElement node) {
    if (node.awaitKeyword != null) found = true;
    super.visitForElement(node);
  }

  @override
  void visitFunctionExpression(FunctionExpression node) {}
}
