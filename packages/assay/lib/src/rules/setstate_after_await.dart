import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/token.dart';
import 'package:analyzer/dart/ast/visitor.dart';
import 'package:analyzer/dart/element/element.dart';
import 'package:assay/src/rule_core/resolved_unit.dart';
import 'package:assay/src/rule_core/rule.dart';
import 'package:assay/src/rule_core/rule_parameters.dart';
import 'package:assay/src/rule_core/tier.dart';
import 'package:assay/src/rule_core/violation.dart';
import 'package:assay/src/rules/flutter_types.dart';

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
    if (holdsCall) body.accept(_GapWalk(_calls, _afterGap));
  }
}

/// What is known about asynchronous gaps at one point of a function.
///
/// The values are in the order in which one takes over from another where
/// two paths meet: a point that one path does not reach is as the other path
/// left it, and a gap that is open on one path is open.
enum _Gap {
  /// No path reaches the point.
  unreachable,

  /// On every path that reaches the point, no asynchronous gap lies behind,
  /// or a `mounted` check has been passed since the last one.
  closed,

  /// On some path that reaches the point, an asynchronous gap lies behind
  /// with no `mounted` check since.
  open;

  /// What is known where a path in this state meets one in the state
  /// [other].
  _Gap meeting(_Gap other) => index >= other.index ? this : other;

  /// This state after an asynchronous gap.
  _Gap get suspended => this == unreachable ? unreachable : open;

  /// This state where a `mounted` check was true.
  _Gap get checked => this == unreachable ? unreachable : closed;
}

/// Walks one function body in the order its code runs and notes each of the
/// collected calls that is reached with an open gap.
///
/// A statement that repeats or is walked on two kinds of paths is walked
/// more than once; a call is noted when any of the walks reaches it with an
/// open gap.
final class _GapWalk extends RecursiveAstVisitor<void> {
  _GapWalk(this._calls, this._afterGap);

  final Set<MethodInvocation> _calls;
  final Set<MethodInvocation> _afterGap;

  /// What is known where the walk stands.
  _Gap _gap = _Gap.closed;

  /// What is known where a `break` leaves each statement.
  final Map<AstNode, _Gap> _leaving = {};

  /// What is known where a `continue` starts the next round of each loop.
  final Map<AstNode, _Gap> _continuing = {};

  @override
  void visitMethodInvocation(MethodInvocation node) {
    super.visitMethodInvocation(node);
    if (_gap == _Gap.open && _calls.contains(node)) _afterGap.add(node);
  }

  @override
  void visitAwaitExpression(AwaitExpression node) {
    super.visitAwaitExpression(node);
    _gap = _gap.suspended;
  }

  @override
  void visitFunctionExpression(FunctionExpression node) {
    // The function runs when it is called, which is not before it is
    // declared: it starts with the gap of this point behind it. What it
    // does when it runs does not suspend the function around it.
    final around = _gap;
    if (around == _Gap.unreachable) return;
    node.body.accept(this);
    _gap = around;
  }

  @override
  void visitAssertStatement(AssertStatement node) {
    // An assert does not run in a release build: it is no check, and what
    // it awaits is no gap there.
  }

  @override
  void visitAssertInitializer(AssertInitializer node) {}

  @override
  void visitIfStatement(IfStatement node) => _walkIf(
    node.expression,
    node.caseClause,
    node.thenStatement,
    node.elseStatement,
  );

  @override
  void visitIfElement(IfElement node) => _walkIf(
    node.expression,
    node.caseClause,
    node.thenElement,
    node.elseElement,
  );

  @override
  void visitConditionalExpression(ConditionalExpression node) =>
      _walkIf(node.condition, null, node.thenExpression, node.elseExpression);

  /// Walks an `if` with the given parts. A collection `if` and a conditional
  /// expression have the same parts.
  void _walkIf(
    Expression condition,
    CaseClause? caseClause,
    AstNode thenPart,
    AstNode? elsePart,
  ) {
    final _Gap whenTrue;
    final _Gap whenFalse;
    if (caseClause == null) {
      (whenTrue, whenFalse) = _walkCondition(condition);
    } else {
      // With a case, the condition is the value that is matched, and only
      // the `when` clause is a condition.
      condition.accept(this);
      final unmatched = _gap;
      final guard = caseClause.guardedPattern.whenClause?.expression;
      if (guard == null) {
        (whenTrue, whenFalse) = (unmatched, unmatched);
      } else {
        final (guardTrue, guardFalse) = _walkCondition(guard);
        (whenTrue, whenFalse) = (guardTrue, unmatched.meeting(guardFalse));
      }
    }
    _gap = whenTrue;
    thenPart.accept(this);
    final afterThen = _gap;
    _gap = whenFalse;
    elsePart?.accept(this);
    _gap = afterThen.meeting(_gap);
  }

  /// Walks [condition] and gives what is known where it was true and where
  /// it was false.
  (_Gap, _Gap) _walkCondition(Expression condition) {
    switch (condition) {
      case ParenthesizedExpression(:final expression):
        return _walkCondition(expression);
      case PrefixExpression(:final operator, :final operand)
          when operator.type == TokenType.BANG:
        final (whenTrue, whenFalse) = _walkCondition(operand);
        return (whenFalse, whenTrue);
      case BinaryExpression(
        :final leftOperand,
        :final operator,
        :final rightOperand,
      ):
        switch (operator.type) {
          case TokenType.AMPERSAND_AMPERSAND:
            final (leftTrue, leftFalse) = _walkCondition(leftOperand);
            _gap = leftTrue;
            final (rightTrue, rightFalse) = _walkCondition(rightOperand);
            return (rightTrue, leftFalse.meeting(rightFalse));
          case TokenType.BAR_BAR:
            final (leftTrue, leftFalse) = _walkCondition(leftOperand);
            _gap = leftFalse;
            final (rightTrue, rightFalse) = _walkCondition(rightOperand);
            return (leftTrue.meeting(rightTrue), rightFalse);
          case TokenType.EQ_EQ || TokenType.BANG_EQ:
            // `mounted == false` and the like: a condition compared with
            // `true` or `false`.
            final (compared, literal) = switch ((
              leftOperand.unParenthesized,
              rightOperand.unParenthesized,
            )) {
              (final other, BooleanLiteral(:final value)) ||
              (BooleanLiteral(:final value), final other) => (other, value),
              _ => (null, null),
            };
            if (compared != null && literal != null) {
              final (whenTrue, whenFalse) = _walkCondition(compared);
              return (operator.type == TokenType.EQ_EQ) == literal
                  ? (whenTrue, whenFalse)
                  : (whenFalse, whenTrue);
            }
        }
    }
    if (_isMounted(condition)) return (_gap.checked, _gap);
    condition.accept(this);
    return (_gap, _gap);
  }

  /// Whether [expression] reads the `mounted` of Flutter's `State` or of
  /// its `BuildContext`: `mounted`, `this.mounted`, `context.mounted`.
  static bool _isMounted(Expression expression) {
    final element = switch (expression) {
      SimpleIdentifier(:final element) => element,
      PrefixedIdentifier(:final identifier) => identifier.element,
      PropertyAccess(:final propertyName) => propertyName.element,
      _ => null,
    };
    return element is GetterElement &&
        element.name == _mounted &&
        isDeclaredInFlutter(element);
  }

  static const _mounted = 'mounted';

  @override
  void visitBinaryExpression(BinaryExpression node) {
    switch (node.operator.type) {
      case TokenType.AMPERSAND_AMPERSAND || TokenType.BAR_BAR:
        final (whenTrue, whenFalse) = _walkCondition(node);
        _gap = whenTrue.meeting(whenFalse);
      case TokenType.QUESTION_QUESTION:
        // The right operand runs only when the left one is null.
        node.leftOperand.accept(this);
        final withoutRight = _gap;
        node.rightOperand.accept(this);
        _gap = withoutRight.meeting(_gap);
      default:
        super.visitBinaryExpression(node);
    }
  }

  @override
  void visitWhileStatement(WhileStatement node) {
    var after = _Gap.unreachable;
    _walkRounds(() {
      final (whenTrue, whenFalse) = _walkCondition(node.condition);
      after = after.meeting(whenFalse);
      _gap = whenTrue;
      node.body.accept(this);
      _gap = _gap.meeting(_taken(_continuing, node));
    });
    _gap = after.meeting(_taken(_leaving, node));
  }

  @override
  void visitDoStatement(DoStatement node) {
    var after = _Gap.unreachable;
    _walkRounds(() {
      node.body.accept(this);
      _gap = _gap.meeting(_taken(_continuing, node));
      final (whenTrue, whenFalse) = _walkCondition(node.condition);
      after = after.meeting(whenFalse);
      _gap = whenTrue;
    });
    _gap = after.meeting(_taken(_leaving, node));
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
    var after = _Gap.unreachable;
    switch (parts) {
      case ForEachParts(:final iterable):
        iterable.accept(this);
        // An `await for` waits for each event, and for the end of the
        // stream.
        if (isAwaited) _gap = _gap.suspended;
        _walkRounds(() {
          after = after.meeting(_gap);
          body.accept(this);
          _gap = _gap.meeting(_taken(_continuing, loop));
          if (isAwaited) _gap = _gap.suspended;
        });
        after = after.meeting(_gap);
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
            final (whenTrue, whenFalse) = _walkCondition(condition);
            after = after.meeting(whenFalse);
            _gap = whenTrue;
          }
          body.accept(this);
          _gap = _gap.meeting(_taken(_continuing, loop));
          updaters.accept(this);
        });
    }
    _gap = after.meeting(_taken(_leaving, loop));
  }

  /// Walks the rounds of a loop: [round] walks one round from where the walk
  /// stands and leaves the walk at its end. A later round starts with what
  /// the rounds before it left behind, so the round is walked again until
  /// that adds nothing to what a round starts with.
  void _walkRounds(void Function() round) {
    var start = _gap;
    while (true) {
      _gap = start;
      round();
      final next = start.meeting(_gap);
      if (next == start) return;
      start = next;
    }
  }

  @override
  void visitSwitchStatement(SwitchStatement node) {
    node.expression.accept(this);
    final before = _gap;
    var after = _Gap.unreachable;
    var hasDefault = false;
    for (final member in node.members) {
      _gap = before;
      switch (member) {
        case SwitchDefault():
          hasDefault = true;
        case SwitchCase(:final expression):
          expression.accept(this);
        case SwitchPatternCase(:final guardedPattern):
          final guard = guardedPattern.whenClause?.expression;
          if (guard != null) _gap = _walkCondition(guard).$1;
      }
      // A case with no statements shares those of the case after it.
      if (member.statements.isEmpty && member != node.members.last) continue;
      member.statements.accept(this);
      after = after.meeting(_gap);
    }
    // Without a default, no case may match.
    if (!hasDefault) after = after.meeting(before);
    _gap = after.meeting(_taken(_leaving, node));
  }

  @override
  void visitSwitchExpression(SwitchExpression node) {
    node.expression.accept(this);
    final before = _gap;
    var after = _Gap.unreachable;
    for (final switchCase in node.cases) {
      _gap = before;
      final guard = switchCase.guardedPattern.whenClause?.expression;
      if (guard != null) _gap = _walkCondition(guard).$1;
      switchCase.expression.accept(this);
      after = after.meeting(_gap);
    }
    _gap = after;
  }

  @override
  void visitTryStatement(TryStatement node) {
    final before = _gap;
    node.body.accept(this);
    var completed = _gap;
    final caught = _interrupted(before, node.body);
    var interrupted = caught;
    for (final clause in node.catchClauses) {
      _gap = caught;
      clause.body.accept(this);
      completed = completed.meeting(_gap);
      interrupted = interrupted.meeting(_interrupted(caught, clause.body));
    }
    final finallyBlock = node.finallyBlock;
    if (finallyBlock != null) {
      // The block also runs when an error, a return or a jump leaves the
      // statement at any point. What follows the statement is reached only
      // when the statement completed.
      _gap = interrupted;
      finallyBlock.accept(this);
      _gap = completed;
      finallyBlock.accept(this);
    } else {
      _gap = completed;
    }
  }

  /// What is known where [part], which is entered in the state [before], is
  /// left at any point of it: by an error, a return or a jump. A gap in the
  /// part is then behind, and a check that follows the gap may not have been
  /// reached.
  static _Gap _interrupted(_Gap before, AstNode part) {
    final finder = _SuspensionFinder();
    part.accept(finder);
    return finder.found ? before.suspended : before;
  }

  @override
  void visitLabeledStatement(LabeledStatement node) {
    super.visitLabeledStatement(node);
    _gap = _gap
        .meeting(_taken(_leaving, node))
        .meeting(_taken(_leaving, node.statement));
  }

  @override
  void visitReturnStatement(ReturnStatement node) {
    super.visitReturnStatement(node);
    _gap = _Gap.unreachable;
  }

  @override
  void visitThrowExpression(ThrowExpression node) {
    super.visitThrowExpression(node);
    _gap = _Gap.unreachable;
  }

  @override
  void visitRethrowExpression(RethrowExpression node) {
    _gap = _Gap.unreachable;
  }

  @override
  void visitBreakStatement(BreakStatement node) => _jump(_leaving, node.target);

  @override
  void visitContinueStatement(ContinueStatement node) =>
      _jump(_continuing, node.target);

  /// Carries what is known here to [target], the statement a `break` or a
  /// `continue` goes to. Nothing after the jump is reached from it.
  void _jump(Map<AstNode, _Gap> jumps, AstNode? target) {
    if (target != null) {
      jumps[target] = _gap.meeting(jumps[target] ?? _Gap.unreachable);
    }
    _gap = _Gap.unreachable;
  }

  /// What the jumps to [target] carried there, taken from [jumps].
  static _Gap _taken(Map<AstNode, _Gap> jumps, AstNode target) =>
      jumps.remove(target) ?? _Gap.unreachable;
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
