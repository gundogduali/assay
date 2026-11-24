import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/token.dart';
import 'package:analyzer/dart/ast/visitor.dart';
import 'package:analyzer/dart/element/element.dart';
import 'package:analyzer/dart/element/type.dart';
import 'package:assay/src/configuration/configuration.dart';
import 'package:assay/src/rule_core/resolved_unit.dart';
import 'package:assay/src/rule_core/rule.dart';
import 'package:assay/src/rule_core/rule_parameters.dart';
import 'package:assay/src/rule_core/tier.dart';
import 'package:assay/src/rule_core/violation.dart';
import 'package:assay/src/rules/repeatable.dart';
import 'package:assay/src/rules/same_code.dart';

/// Reports each operation whose two operands are the same code that gives
/// the same value twice, so that its result is known before it runs or is
/// its operand again: `a.id == a.id`, `width - width`, `ready && ready`,
/// `identical(next, next)`.
///
/// The operators are the comparisons `==`, `!=`, `<`, `<=`, `>` and `>=`,
/// the logical `&&` and `||`, `??`, and the arithmetic `-`, `/`, `~/`, `%`
/// and `^`. The two operands are the same when they hold the same tokens
/// and every name in them means the same declaration, as `no_equal_branches`
/// compares branches.
///
/// Both operands must be repeatable: a literal, a constant, a local
/// variable, a parameter, a `final` field and a few reading members of the
/// core library, and what the core operators make of them. A getter written
/// in the source, an index operator and a call can give another value the
/// second time, `watch.elapsedMicroseconds - watch.elapsedMicroseconds`,
/// and are never taken for the same value.
///
/// It does not report:
///
/// - two literals, `1 == 1`, which `literal_only_boolean_expressions`
///   reports where it matters;
/// - `==`, `!=`, `<=` and `>=` on a value that can be a `double`, where
///   `x == x` is the test for NaN;
/// - `==` and `!=` of a type that declares an `==` of its own, which a test
///   of that operator compares with itself on purpose;
/// - an arithmetic or relational operator that is not the core library's
///   own, whose result nothing tells.
///
/// A violation covers the whole operation.
final class IdenticalOperands extends Rule {
  /// Creates the rule.
  const IdenticalOperands();

  @override
  String get name => 'identical_operands';

  @override
  Tier get tier => Tier.blocking;

  @override
  RuleScope get scope => RuleScope.dart;

  @override
  Preset get lowestPreset => Preset.recommended;

  @override
  String get message =>
      'Both operands of this operation are the same value, so its result is '
      'fixed or is that value again.';

  @override
  String get howToFix =>
      'Write the operand that was meant on one side, such as the field of the '
      'other object, or drop the operation.';

  @override
  List<Violation> violationsIn(ResolvedUnit unit, RuleParameters parameters) {
    final operations = <Expression>[];
    unit.unit.accept(_SameOperandCollector(operations, unit));
    return [for (final operation in operations) violationAt(unit, operation)];
  }
}

/// The operators whose operands are compared: those whose result is fixed,
/// or is the operand, when both operands are the same value.
const Set<TokenType> _operators = {
  TokenType.EQ_EQ,
  TokenType.BANG_EQ,
  TokenType.LT,
  TokenType.LT_EQ,
  TokenType.GT,
  TokenType.GT_EQ,
  TokenType.AMPERSAND_AMPERSAND,
  TokenType.BAR_BAR,
  TokenType.QUESTION_QUESTION,
  TokenType.MINUS,
  TokenType.SLASH,
  TokenType.TILDE_SLASH,
  TokenType.PERCENT,
  TokenType.CARET,
};

/// The operators that are the language's own and have no declaration.
const Set<TokenType> _languageOperators = {
  TokenType.AMPERSAND_AMPERSAND,
  TokenType.BAR_BAR,
  TokenType.QUESTION_QUESTION,
};

/// The comparisons that tell NaN from every other value: `x == x` is false
/// and `x <= x` is false only for NaN.
const Set<TokenType> _nanTests = {
  TokenType.EQ_EQ,
  TokenType.BANG_EQ,
  TokenType.LT_EQ,
  TokenType.GT_EQ,
};

/// Collects each operation whose operands are the same repeatable value.
final class _SameOperandCollector extends RecursiveAstVisitor<void> {
  _SameOperandCollector(this._operations, this._unit);

  final List<Expression> _operations;
  final ResolvedUnit _unit;

  @override
  void visitBinaryExpression(BinaryExpression node) {
    final operator = node.operator.type;
    if (_operators.contains(operator) &&
        _isKnownOperator(node, operator) &&
        _areSameValue(node.leftOperand, node.rightOperand) &&
        !_isNanTest(node, operator)) {
      _operations.add(node);
    }
    super.visitBinaryExpression(node);
  }

  @override
  void visitMethodInvocation(MethodInvocation node) {
    if (_comparedByIdentical(node) case (
      final first,
      final second,
    ) when _areSameValue(first, second)) {
      _operations.add(node);
    }
    super.visitMethodInvocation(node);
  }

  /// The two arguments of [node] when it is a call of `identical` of the
  /// core library, or `null` when it is any other call.
  static (Expression, Expression)? _comparedByIdentical(MethodInvocation node) {
    final function = node.methodName.element;
    final isIdentical =
        node.target == null &&
        function is TopLevelFunctionElement &&
        function.library.isDartCore &&
        function.name == 'identical';
    return switch (node.argumentList.arguments) {
      [final first, final second] when isIdentical => (
        first.argumentExpression,
        second.argumentExpression,
      ),
      _ => null,
    };
  }

  /// Whether the operator of [node] is one whose result the rule knows: the
  /// language's own, or one of the core library. An equality is known only
  /// where the core library declares it, not a type of the source.
  static bool _isKnownOperator(BinaryExpression node, TokenType operator) {
    if (_languageOperators.contains(operator)) return true;
    return node.element?.library.isDartCore ?? false;
  }

  static bool _areSameValue(Expression left, Expression right) {
    if (left.unParenthesized is Literal && right.unParenthesized is Literal) {
      return false;
    }
    return sameCode(left, right) && isRepeatable(left) && isRepeatable(right);
  }

  /// Whether [node] can be a test for NaN: a comparison of [_nanTests] of a
  /// value that can be a `double`.
  bool _isNanTest(BinaryExpression node, TokenType operator) =>
      _nanTests.contains(operator) && _canBeDouble(node.leftOperand.staticType);

  bool _canBeDouble(DartType? type) => switch (type) {
    null || DynamicType() || InvalidType() => true,
    TypeParameterType(:final bound) => _canBeDouble(bound),
    _ => _unit.typeSystem.isSubtypeOf(_unit.typeProvider.doubleType, type),
  };
}
