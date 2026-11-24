import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/token.dart';
import 'package:analyzer/dart/ast/visitor.dart';
import 'package:analyzer/dart/element/element.dart';

/// Whether [expression] is repeatable: evaluating it changes nothing, and
/// evaluating it again, with nothing in between, gives the same value, the
/// same object even.
///
/// Only what is known to be so counts. A literal of a number, a string
/// without interpolation, a boolean or null; a constant, among them a
/// `const` collection or object and a value of an enum; a type and a
/// tear-off of a function that is not a method of an object; `this`; a
/// local variable and a parameter; a field or a top-level variable that is
/// `final` or `const`; and the handful of members of the core library that
/// only read what they are called on, such as `length` and `isEmpty`. From
/// these: a chain of `.` and `?.`, the operators of the core library, a
/// test of `is`, a cast, a `!`, a conditional expression and `identical`.
///
/// Everything else may do something or may give another value each time:
/// a getter written in the source, an index operator, a call, an
/// assignment, and a collection, a record or an object that is created
/// anew, which is another object at each evaluation.
bool isRepeatable(Expression expression) =>
    expression.unParenthesized.accept(const _Repeatable()) ?? false;

/// The members of the core library that only read the object they are
/// called on and give the same answer while it is not changed.
const _readingCoreMembers = {
  'length',
  'isEmpty',
  'isNotEmpty',
  'first',
  'last',
  'isNaN',
  'isNegative',
  'isFinite',
  'isInfinite',
  'isEven',
  'isOdd',
  'sign',
  'hashCode',
  'runtimeType',
};

/// The operators that have no declaration: they are the language's own.
const Set<TokenType> _logicalOperators = {
  TokenType.AMPERSAND_AMPERSAND,
  TokenType.BAR_BAR,
  TokenType.QUESTION_QUESTION,
};

/// Answers whether one expression is repeatable; anything it has no visit
/// for is not.
final class _Repeatable extends SimpleAstVisitor<bool> {
  const _Repeatable();

  static bool _each(Iterable<Expression> expressions) =>
      expressions.every(isRepeatable);

  @override
  bool visitBooleanLiteral(BooleanLiteral node) => true;

  @override
  bool visitIntegerLiteral(IntegerLiteral node) => true;

  @override
  bool visitDoubleLiteral(DoubleLiteral node) => true;

  @override
  bool visitNullLiteral(NullLiteral node) => true;

  @override
  bool visitSimpleStringLiteral(SimpleStringLiteral node) => true;

  @override
  bool visitAdjacentStrings(AdjacentStrings node) => _each(node.strings);

  @override
  bool visitSymbolLiteral(SymbolLiteral node) => true;

  @override
  bool visitTypeLiteral(TypeLiteral node) => true;

  @override
  bool visitListLiteral(ListLiteral node) => node.isConst;

  @override
  bool visitSetOrMapLiteral(SetOrMapLiteral node) => node.isConst;

  @override
  bool visitRecordLiteral(RecordLiteral node) => node.isConst;

  @override
  bool visitInstanceCreationExpression(InstanceCreationExpression node) =>
      node.isConst;

  @override
  bool visitThisExpression(ThisExpression node) => true;

  @override
  bool visitSimpleIdentifier(SimpleIdentifier node) =>
      _isRepeatableName(node.element);

  @override
  bool visitPrefixedIdentifier(PrefixedIdentifier node) {
    final prefix = node.prefix.element;
    if (prefix is PrefixElement) return _isRepeatableName(node.element);
    return isRepeatable(node.prefix) && _isRepeatableMember(node.element);
  }

  @override
  bool visitPropertyAccess(PropertyAccess node) {
    final target = node.target;
    if (target == null || node.isCascaded) return false;
    final readsOwn = target is SuperExpression || isRepeatable(target);
    return readsOwn && _isRepeatableMember(node.propertyName.element);
  }

  @override
  bool visitPrefixExpression(PrefixExpression node) {
    final operator = node.operator.type;
    final known = node.element == null
        ? operator == TokenType.BANG
        : _isCoreOperator(node.element) && !operator.isIncrementOperator;
    return known && isRepeatable(node.operand);
  }

  @override
  bool visitPostfixExpression(PostfixExpression node) =>
      node.operator.lexeme == '!' && isRepeatable(node.operand);

  @override
  bool visitBinaryExpression(BinaryExpression node) {
    final known = node.element == null
        ? _logicalOperators.contains(node.operator.type)
        : _isCoreOperator(node.element);
    return known && _each([node.leftOperand, node.rightOperand]);
  }

  @override
  bool visitConditionalExpression(ConditionalExpression node) =>
      _each([node.condition, node.thenExpression, node.elseExpression]);

  @override
  bool visitIsExpression(IsExpression node) => isRepeatable(node.expression);

  @override
  bool visitAsExpression(AsExpression node) => isRepeatable(node.expression);

  @override
  bool visitMethodInvocation(MethodInvocation node) {
    final function = node.methodName.element;
    return node.target == null &&
        function is TopLevelFunctionElement &&
        function.library.isDartCore &&
        function.name == 'identical' &&
        _each([
          for (final argument in node.argumentList.arguments)
            argument.argumentExpression,
        ]);
  }

  /// Whether reading the name that resolves to [element] is repeatable.
  static bool _isRepeatableName(Element? element) => switch (element) {
    LocalVariableElement() || FormalParameterElement() => true,
    PropertyAccessorElement() => _isRepeatableMember(element),
    TopLevelFunctionElement() || LocalFunctionElement() => true,
    MethodElement(:final isStatic) => isStatic,
    InterfaceElement() || TypeAliasElement() => true,
    _ => false,
  };

  /// Whether reading the member [element] of an object, or the static or
  /// top-level variable [element] is, is repeatable.
  static bool _isRepeatableMember(Element? element) {
    if (element is MethodElement) return element.isStatic;
    if (element is! GetterElement) return false;
    final variable = element.variable;
    if (element.isOriginVariable) return variable.isFinal || variable.isConst;
    return element.library.isDartCore &&
        _readingCoreMembers.contains(element.name);
  }

  /// Whether [operator], the element of an operator, is one of the core
  /// library.
  static bool _isCoreOperator(Element? operator) =>
      operator?.library?.isDartCore ?? false;
}
