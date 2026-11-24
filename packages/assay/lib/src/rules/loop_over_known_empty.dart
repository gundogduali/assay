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
import 'package:assay/src/rules/local_flow.dart';
import 'package:assay/src/rules/repeatable.dart';

/// Reports a `for`-`in` loop over a list or a set that an `if` has just
/// found empty: `if (items.isEmpty) { for (final item in items) … }`. The
/// loop never runs, and the branch does not do what it reads as doing.
///
/// The `if` tests the emptiness itself: `isEmpty`, `length == 0` or
/// `!isNotEmpty` for its first branch, alone or as an operand of `&&`, and
/// `isNotEmpty`, `length != 0`, `length > 0` or `!isEmpty` alone for its
/// `else`. The condition calls nothing and reads no getter written in the
/// source. The collection is a local variable, a parameter or a final
/// field, read the same way in the test and in the loop, and its type is a
/// `List` or a `Set` of the core library.
///
/// The loop is a statement of the branch itself, and every statement
/// before it in the branch only declares variables with values that run no
/// code: a call, an assignment or any other statement before the loop
/// could fill the collection, and the loop is then not reported.
///
/// A violation covers the head of the loop, from `for` to its `)`.
final class LoopOverKnownEmpty extends Rule {
  /// Creates the rule.
  const LoopOverKnownEmpty();

  @override
  String get name => 'loop_over_known_empty';

  @override
  Tier get tier => Tier.advisory;

  @override
  RuleScope get scope => RuleScope.dart;

  @override
  Preset get lowestPreset => Preset.strict;

  @override
  String get message =>
      'This loop runs over a collection that the condition around it has '
      'just found empty, so it never runs.';

  @override
  String get howToFix =>
      'Loop in the branch where the collection has elements, or test the '
      'collection that was meant.';

  @override
  List<Violation> violationsIn(ResolvedUnit unit, RuleParameters parameters) {
    final loops = <ForStatement>[];
    unit.unit.accept(_LoopsOverEmpty(loops));
    return [
      for (final loop in loops)
        violationBetween(unit, loop.forKeyword, loop.rightParenthesis),
    ];
  }
}

/// Collects each loop over a collection found empty.
final class _LoopsOverEmpty extends RecursiveAstVisitor<void> {
  _LoopsOverEmpty(this._loops);

  final List<ForStatement> _loops;

  @override
  void visitIfStatement(IfStatement node) {
    final condition = node.expression;
    if (node.caseClause == null && isRepeatable(condition)) {
      if (_emptyTested(condition) case final empty?) {
        _addLoopsOver(empty, node.thenStatement);
      }
      final otherwise = node.elseStatement;
      if (otherwise != null) {
        if (_notEmptyTested(condition) case final empty?) {
          _addLoopsOver(empty, otherwise);
        }
      }
    }
    super.visitIfStatement(node);
  }

  void _addLoopsOver(Element collection, Statement branch) {
    final statements = branch is Block ? branch.statements : [branch];
    for (final statement in statements) {
      if (statement case ForStatement(
        forLoopParts: ForEachParts(:final iterable),
        awaitKeyword: null,
      ) when _collectionOf(iterable) == collection) {
        _loops.add(statement);
      }
      if (!_runsNoCode(statement)) return;
    }
  }
}

/// The collection that [condition] finds empty when it is true.
Element? _emptyTested(Expression condition) =>
    switch (condition.unParenthesized) {
      BinaryExpression(:final leftOperand, :final operator, :final rightOperand)
          when operator.type == TokenType.AMPERSAND_AMPERSAND =>
        _emptyTested(leftOperand) ?? _emptyTested(rightOperand),
      PrefixExpression(:final operator, :final operand)
          when operator.type == TokenType.BANG =>
        _readOf(operand, 'isNotEmpty'),
      final BinaryExpression comparison => _lengthComparedWithZero(
        comparison,
        const {TokenType.EQ_EQ},
      ),
      final other => _readOf(other, 'isEmpty'),
    };

/// The collection that [condition] finds not empty when it is true.
Element? _notEmptyTested(Expression condition) =>
    switch (condition.unParenthesized) {
      PrefixExpression(:final operator, :final operand)
          when operator.type == TokenType.BANG =>
        _readOf(operand, 'isEmpty'),
      final BinaryExpression comparison => _lengthComparedWithZero(
        comparison,
        const {TokenType.BANG_EQ, TokenType.GT},
      ),
      final other => _readOf(other, 'isNotEmpty'),
    };

/// The collection whose `length` [comparison] compares with `0` by one of
/// [operators], the length on the left.
Element? _lengthComparedWithZero(
  BinaryExpression comparison,
  Set<TokenType> operators,
) {
  final zero = comparison.rightOperand.unParenthesized;
  if (!operators.contains(comparison.operator.type) ||
      zero is! IntegerLiteral ||
      zero.value != 0) {
    return null;
  }
  return _readOf(comparison.leftOperand, 'length');
}

/// The collection of which [expression] reads the member [member].
Element? _readOf(Expression expression, String member) =>
    switch (expression.unParenthesized) {
      PrefixedIdentifier(:final prefix, :final identifier)
          when identifier.name == member =>
        _collectionOf(prefix),
      PropertyAccess(:final target?, :final propertyName, :final operator)
          when propertyName.name == member &&
              operator.type == TokenType.PERIOD =>
        _collectionOf(target),
      _ => null,
    };

/// What [expression] names, where it is a local variable, a parameter or
/// a final field, of a `List` or a `Set` of the core library.
Element? _collectionOf(Expression expression) {
  final named = switch (expression.unParenthesized) {
    final SimpleIdentifier identifier => identifier.element,
    PropertyAccess(:final target?, :final propertyName)
        when target is ThisExpression =>
      propertyName.element,
    _ => null,
  };
  final variable = switch (named) {
    GetterElement(:final variable) when variable is FieldElement =>
      variable.isFinal ? variable : null,
    final Element local? when isLocal(local) => local,
    _ => null,
  };
  if (variable is! VariableElement || !_isListOrSet(variable.type)) {
    return null;
  }
  return variable.baseElement;
}

bool _isListOrSet(DartType type) =>
    type is InterfaceType && (type.isDartCoreList || type.isDartCoreSet);

/// Whether [statement] only declares variables with values that run no
/// code.
bool _runsNoCode(Statement statement) => switch (statement) {
  VariableDeclarationStatement(:final variables) => variables.variables.every(
    (declared) =>
        declared.initializer == null || isRepeatable(declared.initializer!),
  ),
  EmptyStatement() => true,
  _ => false,
};
