import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/token.dart';
import 'package:analyzer/dart/ast/visitor.dart';
import 'package:assay/src/metrics/function_syntax.dart';

/// The cognitive complexity of [function]: how hard its flow is to follow
/// when it is read from top to bottom. It is 0 for a function whose flow
/// has no break, and each break adds to it, more the deeper it stands.
///
/// The body stands at level 0, and what a construct runs stands one level
/// deeper than the construct; what an `if` tests, what a switch tests and
/// what a loop iterates stand at the level of their statement, and so do
/// the pattern and the guard of a case.
///
/// - An `if` statement or element, with or without a `case`, a conditional
///   expression, a `switch` statement or expression as a whole, a loop (a
///   `for`, `for`-`in` or `await for`, a `while`, a `do`, a `for` element)
///   and a catch clause add 1 and their level.
/// - An `else if` adds 1: it goes on with the chain at the level of the
///   first `if`. An `else` adds 1, and so does a `break` or a `continue`
///   to a label.
/// - The operators `&&` and `||` of one logical expression, with
///   parentheses and `!` between them, add 1 for each run of one of them,
///   read from left to right: `a && b && c` adds 1, `a && b || c` 2.
///
/// Nothing else adds: not a `try` or a `finally`, whose bodies stay at the
/// level of the `try`, a block, a case by itself, the shorthand of `??`,
/// `??=`, `?.`, `?..`, a `!` after a value and a cascade, `await`,
/// `return`, `throw` and `rethrow`, a jump with no label, the `||` and `&&`
/// of a pattern, or a call of the function itself. An `assert` adds
/// nothing, its condition included, as it is not in a release build.
///
/// A constructor's initializers count with its body, at level 0. A
/// function declared inside [function] has its own cognitive complexity
/// and adds nothing here.
int cognitiveComplexityOf(FunctionSyntax function) {
  final counter = _BreakCounter();
  for (final initializer in function.initializers) {
    initializer.accept(counter);
  }
  function.body.accept(counter);
  return counter.count;
}

final class _BreakCounter extends RecursiveAstVisitor<void> {
  int count = 0;

  int _level = 0;

  @override
  void visitFunctionExpression(FunctionExpression node) {
    // A nested function has its own cognitive complexity.
  }

  @override
  void visitAssertStatement(AssertStatement node) {
    // An assert is not in a release build.
  }

  @override
  void visitAssertInitializer(AssertInitializer node) {
    // An assert is not in a release build.
  }

  @override
  void visitIfStatement(IfStatement node) => _ifStatement(node, chained: false);

  @override
  void visitIfElement(IfElement node) => _ifElement(node, chained: false);

  /// The `if` statement [node], which continues a chain of `else if` at
  /// the level of its first `if` where [chained].
  void _ifStatement(IfStatement node, {required bool chained}) {
    count += chained ? 1 : 1 + _level;
    node.expression.accept(this);
    node.caseClause?.accept(this);
    _oneLevelIn(() => node.thenStatement.accept(this));
    switch (node.elseStatement) {
      case final IfStatement next:
        _ifStatement(next, chained: true);
      case final Statement otherwise:
        count++;
        _oneLevelIn(() => otherwise.accept(this));
      case null:
    }
  }

  /// The `if` element [node], as [_ifStatement].
  void _ifElement(IfElement node, {required bool chained}) {
    count += chained ? 1 : 1 + _level;
    node.expression.accept(this);
    node.caseClause?.accept(this);
    _oneLevelIn(() => node.thenElement.accept(this));
    switch (node.elseElement) {
      case final IfElement next:
        _ifElement(next, chained: true);
      case final CollectionElement otherwise:
        count++;
        _oneLevelIn(() => otherwise.accept(this));
      case null:
    }
  }

  @override
  void visitConditionalExpression(ConditionalExpression node) {
    count += 1 + _level;
    node.condition.accept(this);
    _oneLevelIn(() {
      node.thenExpression.accept(this);
      node.elseExpression.accept(this);
    });
  }

  @override
  void visitSwitchStatement(SwitchStatement node) {
    count += 1 + _level;
    node.expression.accept(this);
    for (final member in node.members) {
      _headOf(member)?.accept(this);
      _oneLevelIn(() => member.statements.accept(this));
    }
  }

  @override
  void visitSwitchExpression(SwitchExpression node) {
    count += 1 + _level;
    node.expression.accept(this);
    for (final member in node.cases) {
      member.guardedPattern.accept(this);
      _oneLevelIn(() => member.expression.accept(this));
    }
  }

  @override
  void visitForStatement(ForStatement node) {
    count += 1 + _level;
    node.forLoopParts.accept(this);
    _oneLevelIn(() => node.body.accept(this));
  }

  @override
  void visitForElement(ForElement node) {
    count += 1 + _level;
    node.forLoopParts.accept(this);
    _oneLevelIn(() => node.body.accept(this));
  }

  @override
  void visitWhileStatement(WhileStatement node) {
    count += 1 + _level;
    node.condition.accept(this);
    _oneLevelIn(() => node.body.accept(this));
  }

  @override
  void visitDoStatement(DoStatement node) {
    count += 1 + _level;
    _oneLevelIn(() => node.body.accept(this));
    node.condition.accept(this);
  }

  @override
  void visitCatchClause(CatchClause node) {
    count += 1 + _level;
    _oneLevelIn(() => node.body.accept(this));
  }

  @override
  void visitBreakStatement(BreakStatement node) {
    if (node.label != null) count++;
  }

  @override
  void visitContinueStatement(ContinueStatement node) {
    if (node.label != null) count++;
  }

  @override
  void visitBinaryExpression(BinaryExpression node) {
    if (_isLogical(node) && !_continuesALogicalExpression(node)) {
      count += _runsOf(node);
    }
    super.visitBinaryExpression(node);
  }

  void _oneLevelIn(void Function() visit) {
    _level++;
    visit();
    _level--;
  }

  /// What the case [member] tests: its pattern with its guard, or its
  /// expression; none for a `default`.
  static AstNode? _headOf(SwitchMember member) => switch (member) {
    SwitchPatternCase(:final guardedPattern) => guardedPattern,
    SwitchCase(:final expression) => expression,
    SwitchDefault() => null,
  };
}

/// How many runs of one operator the `&&` and `||` of the logical
/// expression [expression] make, read from left to right: each change from
/// one of them to the other starts a run.
int _runsOf(Expression expression) {
  final operators = _logicalOperatorsOf(expression);
  var runs = 0;
  for (final (index, operator) in operators.indexed) {
    if (index == 0 || operator != operators[index - 1]) runs++;
  }
  return runs;
}

/// The operators `&&` and `||` of [expression], from left to right, with
/// parentheses and `!` between them: those of one logical expression.
List<TokenType> _logicalOperatorsOf(Expression expression) =>
    switch (expression) {
      ParenthesizedExpression(:final expression) => _logicalOperatorsOf(
        expression,
      ),
      PrefixExpression(:final operator, :final operand)
          when operator.type == TokenType.BANG =>
        _logicalOperatorsOf(operand),
      BinaryExpression(:final operator, :final leftOperand, :final rightOperand)
          when _isLogical(expression) =>
        [
          ..._logicalOperatorsOf(leftOperand),
          operator.type,
          ..._logicalOperatorsOf(rightOperand),
        ],
      _ => const [],
    };

/// Whether [node] is an operand of a `&&` or a `||`, with parentheses and
/// `!` between them: a part of a logical expression that starts above it.
bool _continuesALogicalExpression(Expression node) => switch (node.parent) {
  final ParenthesizedExpression parent => _continuesALogicalExpression(parent),
  final PrefixExpression parent when parent.operator.type == TokenType.BANG =>
    _continuesALogicalExpression(parent),
  final BinaryExpression parent => _isLogical(parent),
  _ => false,
};

bool _isLogical(BinaryExpression node) =>
    node.operator.type == TokenType.AMPERSAND_AMPERSAND ||
    node.operator.type == TokenType.BAR_BAR;
