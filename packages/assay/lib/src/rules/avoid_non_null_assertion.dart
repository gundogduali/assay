import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/token.dart';
import 'package:analyzer/dart/ast/visitor.dart';
import 'package:analyzer/dart/element/element.dart';
import 'package:assay/src/rule_core/resolved_unit.dart';
import 'package:assay/src/rule_core/rule.dart';
import 'package:assay/src/rule_core/rule_parameters.dart';
import 'package:assay/src/rule_core/tier.dart';
import 'package:assay/src/rule_core/violation.dart';

/// Reports each use of the `!` null-assertion operator, as a postfix operator
/// on an expression and as a null-assert pattern.
///
/// With [allowGuarded], an assertion is not reported when a null test of the
/// same expression guards it. The exemption is decided from the syntax alone
/// and takes the narrower reading wherever there are two:
///
/// - The expression is a chain of names: identifiers and property accesses
///   with `.`, with or without a leading `this.` and parentheses. A call, a
///   lookup, a `?.` or a `!` in the chain makes it something else.
/// - The guard is `E != null` leading to the assertion, or `E == null`
///   leading away from it: the parts of an `if`, an earlier `if` that always
///   leaves, the right operand of `&&` and `||`, the branches of a
///   conditional expression, the body of a `while` loop. An `assert` is no
///   guard.
/// - The guard is broken when, between the test and the assertion, the
///   expression or a part of its chain is assigned, when the function is
///   suspended there by an `await` or a `yield`, or when the assertion stands
///   in a function that is declared there and so runs later.
///
/// A null-assert pattern is reported whatever stands before it.
///
/// Each violation covers the `!` itself.
final class AvoidNonNullAssertion extends Rule {
  /// Creates the rule.
  const AvoidNonNullAssertion();

  /// The rule parameter that allows an assertion which a null test of the
  /// same expression guards.
  static const allowGuarded = BoolRuleParameter(
    name: 'allow_guarded',
    defaultValue: true,
    description:
        'Whether an assertion guarded by a null test of the same expression '
        'is allowed.',
  );

  @override
  String get name => 'avoid_non_null_assertion';

  @override
  Tier get tier => Tier.blocking;

  @override
  RuleScope get scope => RuleScope.dart;

  @override
  String get message =>
      "The '!' operator throws at run time when the value is null.";

  @override
  String get howToFix =>
      "Handle the null case: test for null, or use '??', '?.' or a "
      'null-check pattern.';

  @override
  RuleParameterSchema get parameterSchema =>
      const RuleParameterSchema([allowGuarded]);

  @override
  List<Violation> violationsIn(ResolvedUnit unit, RuleParameters parameters) {
    final operators = <Token>[];
    unit.unit.accept(
      _NullAssertionCollector(
        operators,
        allowGuarded: parameters.valueOf(allowGuarded),
      ),
    );
    return [for (final operator in operators) violationAt(unit, operator)];
  }
}

/// Collects the `!` token of every null assertion that is reported, in
/// source order.
final class _NullAssertionCollector extends RecursiveAstVisitor<void> {
  _NullAssertionCollector(this._operators, {required this.allowGuarded});

  final List<Token> _operators;

  /// Whether an assertion that a null test guards is left out.
  final bool allowGuarded;

  @override
  void visitPostfixExpression(PostfixExpression node) {
    super.visitPostfixExpression(node);
    if (node.operator.type != TokenType.BANG) return;
    if (allowGuarded && _isGuarded(node)) return;
    _operators.add(node.operator);
  }

  @override
  void visitNullAssertPattern(NullAssertPattern node) {
    super.visitNullAssertPattern(node);
    _operators.add(node.operator);
  }

  /// Whether a null test of the operand of [assertion] guards it, and
  /// nothing between the two breaks that guard.
  ///
  /// The guards are looked for from the assertion outwards, and no further
  /// than the body of the function the assertion stands in: a test outside
  /// that function was made before the function ran.
  static bool _isGuarded(PostfixExpression assertion) {
    final tested = _NameChain.of(assertion.operand);
    if (tested == null) return false;
    AstNode child = assertion;
    for (
      var parent = child.parent;
      parent != null && parent is! FunctionBody;
      child = parent, parent = parent.parent
    ) {
      // The initializer of a late variable runs when the variable is first
      // read, like the body of a function.
      if (parent is VariableDeclaration && parent.isLate) return false;
      for (final guard in _guardsAt(parent, child, tested)) {
        if (!_isBroken(guard, within: parent, tested: tested, at: assertion)) {
          return true;
        }
      }
    }
    return false;
  }

  /// The null tests of [tested] that [parent] holds for its child [child]:
  /// that `tested` is not null whenever [child] runs.
  static Iterable<_Guard> _guardsAt(
    AstNode parent,
    AstNode child,
    _NameChain tested,
  ) sync* {
    switch (parent) {
      case IfStatement(
        :final expression,
        :final caseClause,
        :final thenStatement,
        :final elseStatement,
      ):
        yield* _guardsOfIf(
          tested,
          child,
          condition: expression,
          caseClause: caseClause,
          thenPart: thenStatement,
          elsePart: elseStatement,
        );
      case IfElement(
        :final expression,
        :final caseClause,
        :final thenElement,
        :final elseElement,
      ):
        yield* _guardsOfIf(
          tested,
          child,
          condition: expression,
          caseClause: caseClause,
          thenPart: thenElement,
          elsePart: elseElement,
        );
      case ConditionalExpression(
        :final condition,
        :final thenExpression,
        :final elseExpression,
      ):
        yield* _guardsOfIf(
          tested,
          child,
          condition: condition,
          caseClause: null,
          thenPart: thenExpression,
          elsePart: elseExpression,
        );
      case BinaryExpression(
            :final leftOperand,
            :final operator,
            :final rightOperand,
          )
          when identical(child, rightOperand):
        final test = switch (operator.type) {
          TokenType.AMPERSAND_AMPERSAND => tested.notNullTestIn(leftOperand),
          TokenType.BAR_BAR => tested.nullTestIn(leftOperand),
          _ => null,
        };
        if (test != null) yield _Guard(test);
      case WhileStatement(:final condition, :final body)
          when identical(child, body):
        final test = tested.notNullTestIn(condition);
        if (test != null) yield _Guard(test);
      case Block(:final statements):
        // The nearest earlier `if` first: it has the least between its test
        // and the assertion.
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
  }

  /// The guard that an `if` with the given parts holds for [child], which is
  /// one of them. A collection `if` and a conditional expression have the
  /// same parts.
  ///
  /// With a [caseClause], [condition] is the value that is matched, and only
  /// the `when` clause is a condition. The else-part then runs also when the
  /// value does not match, so no test leads to it.
  static Iterable<_Guard> _guardsOfIf(
    _NameChain tested,
    AstNode child, {
    required Expression condition,
    required CaseClause? caseClause,
    required AstNode thenPart,
    required AstNode? elsePart,
  }) sync* {
    if (identical(child, thenPart)) {
      final test = tested.notNullTestIn(
        caseClause == null
            ? condition
            : caseClause.guardedPattern.whenClause?.expression,
      );
      if (test != null) yield _Guard(test);
    } else if (identical(child, elsePart) && caseClause == null) {
      final test = tested.nullTestIn(condition);
      if (test != null) yield _Guard(test, notOnTheWay: thenPart);
    }
  }

  /// Whether [statement] never completes normally, as far as its own words
  /// say: a `return`, a `break`, a `continue`, a statement that is a `throw`
  /// or a `rethrow`, or a block that ends in one of them.
  ///
  /// A call of a function that returns `Never` is not recognised.
  static bool _alwaysLeaves(Statement statement) => switch (statement) {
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

  /// Whether something between the test of [guard] and the assertion [at]
  /// breaks the guard. [within] is the node that holds both.
  static bool _isBroken(
    _Guard guard, {
    required AstNode within,
    required _NameChain tested,
    required PostfixExpression at,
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
      to: at.operator.offset,
      loop: loop,
      notOnTheWay: guard.notOnTheWay,
    );
    within.accept(finder);
    return finder.found;
  }

  /// Whether [node] is a loop that runs [inner], a node in it, once for each
  /// of its rounds. What a `for` loop iterates over, and what it declares
  /// or does before its first round, runs once only.
  static bool _repeats(AstNode node, AstNode inner) {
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
    return once == null || !_isIn(inner, once);
  }

  static bool _isIn(AstNode node, AstNode outer) =>
      node.offset >= outer.offset && node.end <= outer.end;
}

/// A null test that says an expression is not null where an assertion stands.
final class _Guard {
  const _Guard(this.test, {this.notOnTheWay});

  /// The comparison with `null`.
  final BinaryExpression test;

  /// The part between the test and the assertion that runs only when the
  /// expression is null, and so never before the assertion: the then-part of
  /// an `if (E == null)`.
  final AstNode? notOnTheWay;
}

/// An expression that is a chain of names: `a`, `a.b`, `this.a.b`.
///
/// Two chains are the same expression when they have the same names and
/// their first names are the same declaration. A leading `this.` and
/// parentheses make no difference.
final class _NameChain {
  const _NameChain._(this.names, this._first);

  /// The names of the chain, without a leading `this`.
  final List<String> names;

  /// What the first name of the chain refers to. It tells a field from a
  /// local variable of the same name.
  final Element _first;

  /// The chain that [expression] is, or `null` when it is anything else: a
  /// call, a lookup, a null-aware access, an assertion.
  static _NameChain? of(Expression expression) {
    final identifiers = <SimpleIdentifier>[];
    if (!_addNames(expression, identifiers)) return null;
    final first = identifiers.first.element?.baseElement;
    if (first == null) return null;
    return _NameChain._([
      for (final identifier in identifiers) identifier.name,
    ], first);
  }

  static bool _addNames(Expression expression, List<SimpleIdentifier> names) {
    switch (expression.unParenthesized) {
      case final SimpleIdentifier identifier:
        names.add(identifier);
      case PrefixedIdentifier(:final prefix, :final identifier):
        names
          ..add(prefix)
          ..add(identifier);
      case PropertyAccess(:final target?, :final operator, :final propertyName)
          when operator.type == TokenType.PERIOD:
        if (target.unParenthesized is! ThisExpression &&
            !_addNames(target, names)) {
          return false;
        }
        names.add(propertyName);
      default:
        return false;
    }
    return true;
  }

  /// The names of the chain that the target [target] of an assignment is,
  /// or `null` when it is no chain of names.
  ///
  /// This reads more targets as a chain than [of] does, because an
  /// assignment that is taken for one breaks a guard: `a?.b`, `a!.b` and the
  /// `..b` of a cascade on `a` are all read as `a.b`.
  static List<String>? namesOfTarget(Expression target) {
    final names = <String>[];
    return _addTargetNames(target, names) ? names : null;
  }

  static bool _addTargetNames(Expression expression, List<String> names) {
    switch (expression.unParenthesized) {
      case SimpleIdentifier(:final name):
        names.add(name);
      case PrefixedIdentifier(:final prefix, :final identifier):
        names
          ..add(prefix.name)
          ..add(identifier.name);
      case PropertyAccess(:final realTarget, :final propertyName):
        if (realTarget.unParenthesized is! ThisExpression &&
            !_addTargetNames(realTarget, names)) {
          return false;
        }
        names.add(propertyName.name);
      case PostfixExpression(:final operand, :final operator)
          when operator.type == TokenType.BANG:
        return _addTargetNames(operand, names);
      default:
        return false;
    }
    return true;
  }

  /// The test `this != null` in [condition]: the condition itself, or one
  /// of the operands of a chain of `&&`. The last one, when there are
  /// several.
  BinaryExpression? notNullTestIn(Expression? condition) => _testIn(
    condition,
    comparison: TokenType.BANG_EQ,
    joining: TokenType.AMPERSAND_AMPERSAND,
  );

  /// The test `this == null` in [condition]: the condition itself, or one
  /// of the operands of a chain of `||`. The last one, when there are
  /// several.
  BinaryExpression? nullTestIn(Expression? condition) => _testIn(
    condition,
    comparison: TokenType.EQ_EQ,
    joining: TokenType.BAR_BAR,
  );

  BinaryExpression? _testIn(
    Expression? condition, {
    required TokenType comparison,
    required TokenType joining,
  }) {
    final expression = condition?.unParenthesized;
    if (expression is! BinaryExpression) return null;
    final type = expression.operator.type;
    if (type == joining) {
      return _testIn(
            expression.rightOperand,
            comparison: comparison,
            joining: joining,
          ) ??
          _testIn(
            expression.leftOperand,
            comparison: comparison,
            joining: joining,
          );
    }
    if (type != comparison) return null;
    final compared = switch ((
      expression.leftOperand.unParenthesized,
      expression.rightOperand.unParenthesized,
    )) {
      (NullLiteral(), final other) || (final other, NullLiteral()) => other,
      _ => null,
    };
    if (compared == null) return null;
    return _isSameAs(_NameChain.of(compared)) ? expression : null;
  }

  bool _isSameAs(_NameChain? other) =>
      other != null &&
      other._first == _first &&
      _startsWith(other.names) &&
      other.names.length == names.length;

  /// Whether the chain is [prefix] or goes on from it: `a.b.c` starts with
  /// `a`, with `a.b` and with `a.b.c`.
  bool _startsWith(List<String> prefix) {
    if (prefix.length > names.length) return false;
    for (var index = 0; index < prefix.length; index++) {
      if (prefix[index] != names[index]) return false;
    }
    return true;
  }

  /// Whether an assignment to the chain of the names [target] can change the
  /// value of this chain: the target is the chain itself or a part it starts
  /// with.
  bool isChangedByAssigning(List<String> target) => _startsWith(target);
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
  final _NameChain tested;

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
      outer != null && _NullAssertionCollector._isIn(node, outer);

  void _assigns(Expression target, AstNode by, int effect) {
    final names = _NameChain.namesOfTarget(target);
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
