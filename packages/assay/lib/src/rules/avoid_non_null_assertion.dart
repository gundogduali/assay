import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/token.dart';
import 'package:analyzer/dart/ast/visitor.dart';
import 'package:assay/src/rule_core/resolved_unit.dart';
import 'package:assay/src/rule_core/rule.dart';
import 'package:assay/src/rule_core/rule_parameters.dart';
import 'package:assay/src/rule_core/tier.dart';
import 'package:assay/src/rule_core/violation.dart';
import 'package:assay/src/rules/null_test_guards.dart';

/// Reports each use of the `!` null-assertion operator, as a postfix operator
/// on an expression and as a null-assert pattern.
///
/// With [allowGuarded], an assertion is not reported when a null test of the
/// same expression guards it. The exemption is decided from the syntax alone
/// and takes the narrower reading wherever there are two:
///
/// - The expression is a chain of names: identifiers and property accesses
///   with `.`, with or without a leading `this.` and parentheses. A call, a
///   lookup, a `?.` or a `!` in the chain makes it something else. A bare
///   `this`, which can be null in an extension on a nullable type, counts
///   as well.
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
    if (allowGuarded && isGuardedByNullTest(node)) return;
    _operators.add(node.operator);
  }

  @override
  void visitNullAssertPattern(NullAssertPattern node) {
    super.visitNullAssertPattern(node);
    _operators.add(node.operator);
  }
}
