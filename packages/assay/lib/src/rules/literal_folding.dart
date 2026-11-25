import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/token.dart';

/// Whether [condition] is made of literals only and folds to `true`:
/// `2 > 1`, `!false`, `'a' != 'b' && 1 <= 1`.
///
/// The literals are those of numbers, booleans, strings without
/// interpolation and null; the operators those of comparison, equality,
/// `!`, `&&`, `||` and the minus of a number. A name, even of a constant,
/// is no literal: `assert(maxItems > 0)` checks a setting of the program
/// and is not judged.
bool foldsToTrue(Expression condition) => _valueOf(condition) == true;

/// What stands for a value that is not known from literals.
const Object _unknown = Object();

/// The value of [expression] where it is made of literals only, and
/// [_unknown] where it is not.
Object? _valueOf(Expression expression) {
  final plain = expression.unParenthesized;
  return switch (plain) {
    BooleanLiteral(:final value) => value,
    IntegerLiteral(:final value?) => value,
    DoubleLiteral(:final value) => value,
    SimpleStringLiteral(:final value) => value,
    NullLiteral() => null,
    PrefixExpression(:final operator, :final operand) => _prefixed(
      operator.type,
      _valueOf(operand),
    ),
    BinaryExpression(
      :final operator,
      :final leftOperand,
      :final rightOperand,
    ) =>
      _combined(operator.type, _valueOf(leftOperand), _valueOf(rightOperand)),
    _ => _unknown,
  };
}

Object _prefixed(TokenType operator, Object? operand) =>
    switch ((operator, operand)) {
      (TokenType.BANG, final bool value) => !value,
      (TokenType.MINUS, final num value) => -value,
      _ => _unknown,
    };

Object _combined(TokenType operator, Object? left, Object? right) {
  if (identical(left, _unknown) || identical(right, _unknown)) return _unknown;
  return switch ((operator, left, right)) {
    (TokenType.EQ_EQ, _, _) => left == right,
    (TokenType.BANG_EQ, _, _) => left != right,
    (TokenType.AMPERSAND_AMPERSAND, final bool a, final bool b) => a && b,
    (TokenType.BAR_BAR, final bool a, final bool b) => a || b,
    (_, final num a, final num b) => _compared(operator, a, b),
    _ => _unknown,
  };
}

Object _compared(TokenType operator, num left, num right) => switch (operator) {
  TokenType.LT => left < right,
  TokenType.GT => left > right,
  TokenType.LT_EQ => left <= right,
  TokenType.GT_EQ => left >= right,
  _ => _unknown,
};
