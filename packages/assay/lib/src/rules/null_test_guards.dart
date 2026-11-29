import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/token.dart';
import 'package:analyzer/dart/ast/visitor.dart';
import 'package:assay/src/rules/name_chain.dart';

/// Whether a null test of the operand of [assertion] guards it, and
/// nothing between the two breaks that guard.
///
/// A bare `this` is tested as a chain of names is: in an extension on a
/// nullable type it can be null, and a test does not promote it.
///
/// The guards are looked for from the assertion outwards, and no further
/// than the body of the function the assertion stands in: a test outside
/// that function was made before the function ran.
bool isGuardedByNullTest(PostfixExpression assertion) =>
    _isGuarded(assertion.operand, assertion, orThis: true);

/// Whether a null test of [value] guards it where it stands, as for the
/// operand of an assertion: `price != null ? '$price' : ''` with `price` a
/// field, which the test does not promote.
bool isGuardedValue(Expression value) => _isGuarded(value, value);

/// Whether a null test of [operand] guards [at], the node that uses it.
/// With [orThis], [operand] may be a bare `this`.
bool _isGuarded(Expression operand, AstNode at, {bool orThis = false}) {
  final tested = NameChain.of(operand, orThis: orThis);
  if (tested == null) return false;
  var child = at;
  for (
    var parent = child.parent;
    parent != null && parent is! FunctionBody;
    child = parent, parent = parent.parent
  ) {
    // The initializer of a late variable runs when the variable is first
    // read, like the body of a function.
    if (parent is VariableDeclaration && parent.isLate) return false;
    for (final guard in _guardsAt(parent, child, tested)) {
      if (!_isBroken(guard, within: parent, tested: tested, at: at)) {
        return true;
      }
    }
  }
  return false;
}

/// The null tests of [tested] that [parent] holds for its child [child]:
/// that `tested` is not null whenever [child] runs.
Iterable<_Guard> _guardsAt(AstNode parent, AstNode child, NameChain tested) {
  final ifParts = _IfParts.of(parent);
  if (ifParts != null) return ifParts.guardsFor(child, tested);
  switch (parent) {
    case BinaryExpression(
          :final leftOperand,
          :final operator,
          :final rightOperand,
        )
        when identical(child, rightOperand):
      return _Guard.ofTest(switch (operator.type) {
        TokenType.AMPERSAND_AMPERSAND => tested.notNullTestIn(leftOperand),
        TokenType.BAR_BAR => tested.nullTestIn(leftOperand),
        _ => null,
      });
    case WhileStatement(:final condition, :final body)
        when identical(child, body):
      return _Guard.ofTest(tested.notNullTestIn(condition));
    case Block(:final statements):
      return _guardsOfEarlierIfs(statements, child, tested);
    default:
      return const [];
  }
}

/// The guards that the statements before [child] in [statements] hold for
/// it: each `if (E == null)` without an else-part that always leaves.
Iterable<_Guard> _guardsOfEarlierIfs(
  List<Statement> statements,
  AstNode child,
  NameChain tested,
) sync* {
  // The nearest earlier `if` first: it has the least between its test and
  // the assertion.
  for (final earlier in statements.reversed.skipWhile(
    (statement) => !identical(statement, child),
  )) {
    if (earlier is! IfStatement || identical(earlier, child)) continue;
    if (earlier.caseClause != null || earlier.elseStatement != null) {
      continue;
    }
    final leaving = earlier.thenStatement;
    if (!_alwaysLeaves(leaving)) continue;
    final test = tested.nullTestIn(earlier.expression);
    if (test != null) yield _Guard(test, notOnTheWay: leaving);
  }
}

/// The parts of an `if`. A collection `if` and a conditional expression have
/// the same parts as the statement.
///
/// With a [caseClause], [condition] is the value that is matched, and only
/// the `when` clause is a condition. The else-part then runs also when the
/// value does not match, so no test leads to it.
final class _IfParts {
  const _IfParts({
    required this.condition,
    required this.caseClause,
    required this.thenPart,
    required this.elsePart,
  });

  final Expression condition;
  final CaseClause? caseClause;
  final AstNode thenPart;
  final AstNode? elsePart;

  /// The parts of [node], or `null` when it is no `if` of any kind.
  static _IfParts? of(AstNode node) => switch (node) {
    IfStatement() => _IfParts(
      condition: node.expression,
      caseClause: node.caseClause,
      thenPart: node.thenStatement,
      elsePart: node.elseStatement,
    ),
    IfElement() => _IfParts(
      condition: node.expression,
      caseClause: node.caseClause,
      thenPart: node.thenElement,
      elsePart: node.elseElement,
    ),
    ConditionalExpression() => _IfParts(
      condition: node.condition,
      caseClause: null,
      thenPart: node.thenExpression,
      elsePart: node.elseExpression,
    ),
    _ => null,
  };

  /// The guard that the `if` holds for [child], which is one of its parts.
  List<_Guard> guardsFor(AstNode child, NameChain tested) {
    final caseClause = this.caseClause;
    if (identical(child, thenPart)) {
      return _Guard.ofTest(
        tested.notNullTestIn(
          caseClause == null
              ? condition
              : caseClause.guardedPattern.whenClause?.expression,
        ),
      );
    }
    if (identical(child, elsePart) && caseClause == null) {
      return _Guard.ofTest(tested.nullTestIn(condition), notOnTheWay: thenPart);
    }
    return const [];
  }
}

/// Whether [statement] never completes normally, as far as its own words
/// say: a `return`, a `break`, a `continue`, a statement that is a `throw`
/// or a `rethrow`, or a block that ends in one of them.
///
/// A call of a function that returns `Never` is not recognised.
bool _alwaysLeaves(Statement statement) => switch (statement) {
  ReturnStatement() || BreakStatement() || ContinueStatement() => true,
  ExpressionStatement(:final expression) =>
    switch (expression.unParenthesized) {
      ThrowExpression() || RethrowExpression() => true,
      _ => false,
    },
  Block(:final statements) =>
    statements.isNotEmpty && _alwaysLeaves(statements.last),
  _ => false,
};

/// Whether something between the test of [guard] and [at], an assertion
/// or a value it guards, breaks the guard. [within] is the node that holds
/// both.
bool _isBroken(
  _Guard guard, {
  required AstNode within,
  required NameChain tested,
  required AstNode at,
}) {
  final from = guard.test.end;
  // A loop that begins after the test runs again without the test being
  // made again, so what stands later in it comes before the assertion as
  // well.
  AstNode? loop;
  for (
    AstNode? node = at;
    node != null && !identical(node, within);
    node = node.parent
  ) {
    if (node.offset >= from && _repeats(node, at)) loop = node;
  }
  final finder = _BreakFinder(
    tested: tested,
    from: from,
    to: at is PostfixExpression ? at.operator.offset : at.offset,
    loop: loop,
    notOnTheWay: guard.notOnTheWay,
  );
  within.accept(finder);
  return finder.found;
}

/// Whether [node] is a loop that runs [inner], a node in it, once for each
/// of its rounds. What a `for` loop iterates over, and what it declares
/// or does before its first round, runs once only.
bool _repeats(AstNode node, AstNode inner) {
  final ForLoopParts parts;
  switch (node) {
    case WhileStatement() || DoStatement():
      return true;
    case ForStatement(:final forLoopParts) || ForElement(:final forLoopParts):
      parts = forLoopParts;
    default:
      return false;
  }
  final once = switch (parts) {
    ForEachParts(:final iterable) => iterable,
    ForPartsWithDeclarations(:final variables) => variables,
    ForPartsWithExpression(:final initialization) => initialization,
    ForPartsWithPattern(:final variables) => variables,
  };
  return once == null || !_isWithin(inner, once);
}

bool _isWithin(AstNode node, AstNode outer) =>
    node.offset >= outer.offset && node.end <= outer.end;

/// A null test that says an expression is not null where an assertion stands.
final class _Guard {
  const _Guard(this.test, {this.notOnTheWay});

  /// The one guard that [test] is, and none when there is no test.
  static List<_Guard> ofTest(BinaryExpression? test, {AstNode? notOnTheWay}) =>
      [if (test != null) _Guard(test, notOnTheWay: notOnTheWay)];

  /// The comparison with `null`.
  final BinaryExpression test;

  /// The part between the test and the assertion that runs only when the
  /// expression is null, and so never before the assertion: the then-part of
  /// an `if (E == null)`.
  final AstNode? notOnTheWay;
}

/// Finds what breaks a guard between its test and the assertion: an
/// assignment to the tested chain or to a part of it, and a place where the
/// function is suspended.
///
/// Each of them takes effect at one offset: an assignment after its value,
/// an `await` after its operand, a loop that assigns or awaits before its
/// body. An assignment whose value holds the assertion therefore breaks
/// nothing, as in `node = node.next!`.
final class _BreakFinder extends RecursiveAstVisitor<void> {
  _BreakFinder({
    required this.tested,
    required this.from,
    required this.to,
    required this.loop,
    required this.notOnTheWay,
  });

  /// The chain that the guard tested.
  final NameChain tested;

  /// The end of the test.
  final int from;

  /// The offset of the `!`.
  final int to;

  /// The outermost loop that begins after the test and holds the assertion.
  /// Everything in it comes before the assertion from its second round on.
  final AstNode? loop;

  /// The part that runs only when the tested chain is null.
  final AstNode? notOnTheWay;

  /// Whether something breaks the guard.
  bool found = false;

  /// Notes that [node] breaks a guard at the offset [effect], if that is on
  /// the way from the test to the assertion.
  void _breaksAt(AstNode node, int effect) {
    if (_isIn(node, notOnTheWay)) return;
    if ((effect >= from && effect <= to) || _isIn(node, loop)) found = true;
  }

  static bool _isIn(AstNode node, AstNode? outer) =>
      outer != null && _isWithin(node, outer);

  void _assigns(Expression target, AstNode by, int effect) {
    final names = NameChain.namesOfTarget(target);
    if (names != null && tested.isChangedByAssigning(names)) {
      _breaksAt(by, effect);
    }
  }

  @override
  void visitAssignmentExpression(AssignmentExpression node) {
    _assigns(node.leftHandSide, node, node.end);
    super.visitAssignmentExpression(node);
  }

  @override
  void visitPrefixExpression(PrefixExpression node) {
    if (node.operator.type.isIncrementOperator) {
      _assigns(node.operand, node, node.end);
    }
    super.visitPrefixExpression(node);
  }

  @override
  void visitPostfixExpression(PostfixExpression node) {
    if (node.operator.type.isIncrementOperator) {
      _assigns(node.operand, node, node.end);
    }
    super.visitPostfixExpression(node);
  }

  @override
  void visitAssignedVariablePattern(AssignedVariablePattern node) {
    if (tested.isChangedByAssigning([node.name.lexeme])) {
      final assignment = node.thisOrAncestorOfType<PatternAssignment>();
      _breaksAt(assignment ?? node, (assignment ?? node).end);
    }
    super.visitAssignedVariablePattern(node);
  }

  @override
  void visitForEachPartsWithIdentifier(ForEachPartsWithIdentifier node) {
    // `for (name in values)` assigns before each round of the body.
    _assigns(node.identifier, node, node.end);
    super.visitForEachPartsWithIdentifier(node);
  }

  @override
  void visitAwaitExpression(AwaitExpression node) {
    _breaksAt(node, node.end);
    super.visitAwaitExpression(node);
  }

  @override
  void visitForStatement(ForStatement node) {
    if (node.awaitKeyword != null) _breaksAt(node, node.forLoopParts.end);
    super.visitForStatement(node);
  }

  @override
  void visitForElement(ForElement node) {
    if (node.awaitKeyword != null) _breaksAt(node, node.forLoopParts.end);
    super.visitForElement(node);
  }

  @override
  void visitYieldStatement(YieldStatement node) {
    _breaksAt(node, node.end);
    super.visitYieldStatement(node);
  }
}
