import 'package:analyzer/dart/analysis/results.dart';
import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/token.dart';
import 'package:analyzer/dart/ast/visitor.dart';
import 'package:assay/src/rule_core/rule.dart';
import 'package:assay/src/rule_core/rule_parameters.dart';
import 'package:assay/src/rule_core/tier.dart';
import 'package:assay/src/rule_core/violation.dart';

/// Reports each use of the `!` null-assertion operator, as a postfix operator
/// on an expression and as a null-assert pattern.
///
/// Each violation covers the `!` itself.
final class AvoidNonNullAssertion extends Rule {
  /// Creates the rule.
  const AvoidNonNullAssertion();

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
  List<Violation> violationsIn(
    ResolvedUnitResult unit,
    RuleParameters parameters,
  ) {
    final operators = <Token>[];
    unit.unit.accept(_NullAssertionCollector(operators));
    return [for (final operator in operators) violationAt(unit, operator)];
  }
}

/// Collects the `!` token of every null assertion, in source order.
final class _NullAssertionCollector extends RecursiveAstVisitor<void> {
  _NullAssertionCollector(this._operators);

  final List<Token> _operators;

  @override
  void visitPostfixExpression(PostfixExpression node) {
    super.visitPostfixExpression(node);
    if (node.operator.type == TokenType.BANG) _operators.add(node.operator);
  }

  @override
  void visitNullAssertPattern(NullAssertPattern node) {
    super.visitNullAssertPattern(node);
    _operators.add(node.operator);
  }
}
