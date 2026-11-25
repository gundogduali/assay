/// Which initializers a declaration can take to a later place without
/// changing what runs: values that do nothing when they are evaluated
/// and cannot throw.
library;

import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/element/element.dart';
import 'package:analyzer/dart/element/nullability_suffix.dart';
import 'package:analyzer/dart/element/type.dart';

/// Whether evaluating [expression] does nothing and cannot throw, so that
/// it gives the same value later where nothing it reads has changed.
///
/// A literal of a number, a boolean, `null` or a string, a string with
/// interpolations of such values of a core type; a constant, a value of
/// an enum, a `const` collection or object; a local variable or a
/// parameter that is not `late`; a list, set or map literal of such
/// values; and from these the operators `+`, `-`, `*`, `/`, the
/// comparisons, `==` and `!=` on values of `num`, `String` and `bool`
/// (`*` not on a string, whose count may be wrong),
/// `&&`, `||`, `??`, `!`, a unary minus, a conditional expression and a
/// test of `is`. Everything else may do something: a call, a getter
/// written in the source, an index operator, a cast, a `!` after a value,
/// and `~/` and `%`, which throw on zero.
bool isMovableValue(Expression expression) {
  final value = expression.unParenthesized;
  return switch (value) {
    Literal() => _isMovableLiteral(value),
    SimpleIdentifier(:final element) => _isSettledName(element),
    PrefixedIdentifier(:final element) => _isConstant(element),
    PropertyAccess(:final propertyName) => _isConstant(propertyName.element),
    InstanceCreationExpression(:final isConst) => isConst,
    _ => _isMovableOperation(value),
  };
}

/// Whether the literal [literal] does nothing when it is evaluated: a
/// simple literal, a constant collection, a collection of such values, or
/// a string whose interpolations are such values of a core type.
bool _isMovableLiteral(Literal literal) => switch (literal) {
  StringInterpolation(:final elements) => elements.every(_isMovablePart),
  TypedLiteral(:final isConst) when isConst => true,
  ListLiteral(:final elements) => elements.every(_isMovableElement),
  SetOrMapLiteral(:final elements) => elements.every(_isMovableElement),
  _ => true,
};

/// Whether the operation [expression] does nothing and cannot throw.
bool _isMovableOperation(Expression expression) => switch (expression) {
  BinaryExpression() => _isMovableBinary(expression),
  PrefixExpression(:final operator, :final operand) =>
    (operator.lexeme == '!' || operator.lexeme == '-') &&
        _isCoreValue(operand) &&
        isMovableValue(operand),
  ConditionalExpression(
    :final condition,
    :final thenExpression,
    :final elseExpression,
  ) =>
    isMovableValue(condition) &&
        isMovableValue(thenExpression) &&
        isMovableValue(elseExpression),
  IsExpression(:final expression) => isMovableValue(expression),
  _ => false,
};

/// The operators that do nothing and cannot throw on values of a core
/// type.
const _readingOperators = {
  '+',
  '-',
  '*',
  '/',
  '<',
  '>',
  '<=',
  '>=',
  '==',
  '!=',
};

/// The operators of the language itself, for any operands.
const _languageOperators = {'&&', '||', '??'};

bool _isMovableBinary(BinaryExpression node) {
  final operator = node.operator.lexeme;
  if (!isMovableValue(node.leftOperand) || !isMovableValue(node.rightOperand)) {
    return false;
  }
  if (_languageOperators.contains(operator)) return true;
  return _readingOperators.contains(operator) &&
      _isCoreValue(node.leftOperand) &&
      _isCoreValue(node.rightOperand) &&
      (operator != '*' ||
          node.leftOperand.staticType?.isDartCoreString != true);
}

/// Whether the static type of [expression] is `num`, `int`, `double`,
/// `String` or `bool` of `dart:core`, whose operators do nothing more.
bool _isCoreValue(Expression expression) {
  final type = expression.staticType;
  return type is InterfaceType &&
      type.nullabilitySuffix == NullabilitySuffix.none &&
      (type.isDartCoreNum ||
          type.isDartCoreInt ||
          type.isDartCoreDouble ||
          type.isDartCoreString ||
          type.isDartCoreBool);
}

bool _isMovablePart(InterpolationElement part) => switch (part) {
  InterpolationString() => true,
  InterpolationExpression(:final expression) =>
    _isCoreValue(expression) && isMovableValue(expression),
};

bool _isMovableElement(CollectionElement element) => switch (element) {
  Expression() => isMovableValue(element),
  MapLiteralEntry(:final key, :final value) =>
    isMovableValue(key) && isMovableValue(value),
  _ => false,
};

/// Whether [element], named on its own, gives a value that no evaluation
/// changes: a local variable or a parameter that is not `late`, a
/// constant, or a value of an enum.
bool _isSettledName(Element? element) => switch (element) {
  LocalVariableElement(:final isLate) => !isLate,
  FormalParameterElement() => true,
  _ => _isConstant(element),
};

/// Whether [element] is a constant or a value of an enum.
bool _isConstant(Element? element) => switch (element) {
  GetterElement(:final variable) => variable.isConst,
  VariableElement(:final isConst) => isConst,
  _ => false,
};
