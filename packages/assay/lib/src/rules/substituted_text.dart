/// What a fix writes where it puts one expression in the place of another:
/// the text, in brackets where the place would otherwise read it
/// differently.
library;

import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/precedence.dart';

/// The text that takes the place of [replaced]: [text], an expression of
/// [precedence], in brackets where the place of [replaced] binds tighter
/// than [precedence] does.
///
/// A place that takes any expression, such as an argument, an initializer
/// or a statement of its own, never needs them. An operand of a binary
/// operator takes what binds more tightly than the operator, and its left
/// operand also what binds as tightly, unless the operator is an equality
/// or a comparison, two of which cannot stand in a row. Any other place
/// takes what binds at least as tightly as [replaced] did.
String substitutedText(
  Expression replaced,
  String text,
  Precedence precedence,
) => _fits(replaced, precedence) ? text : '($text)';

/// Whether an expression of [precedence] can stand in the place of
/// [expression] as it is.
bool _fits(Expression expression, Precedence precedence) {
  final parent = expression.parent;
  if (parent is BinaryExpression) {
    final operator = parent.precedence;
    final chains =
        operator != Precedence.equality && operator != Precedence.relational;
    return precedence > operator ||
        (precedence == operator && chains && parent.leftOperand == expression);
  }
  return switch (parent) {
    AssignmentExpression(:final rightHandSide) =>
      rightHandSide == expression || precedence >= expression.precedence,
    ParenthesizedExpression() => true,
    Expression() => precedence >= expression.precedence,
    _ => true,
  };
}
