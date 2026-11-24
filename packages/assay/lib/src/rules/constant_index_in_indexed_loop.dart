import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/token.dart';
import 'package:analyzer/dart/ast/visitor.dart';
import 'package:analyzer/dart/element/element.dart';
import 'package:assay/src/configuration/configuration.dart';
import 'package:assay/src/rule_core/resolved_unit.dart';
import 'package:assay/src/rule_core/rule.dart';
import 'package:assay/src/rule_core/rule_parameters.dart';
import 'package:assay/src/rule_core/tier.dart';
import 'package:assay/src/rule_core/violation.dart';
import 'package:assay/src/rules/local_flow.dart';
import 'package:assay/src/rules/name_chain.dart';

/// Reports a constant index into the collection that an indexed `for`
/// loop counts through: `for (var i = 0; i < items.length; i++)
/// use(items[0]);`. The index was meant to be the loop's variable, and
/// every pass reads the same element.
///
/// The loop declares one variable and its condition bounds it by the
/// `length` of a collection that is a chain of names: `i < items.length`,
/// `i <= items.length - 1`, or the same the other way round. Its body
/// does not mention the loop's variable at all, and mentions the
/// collection only to index it or to read its `length`: a body that calls
/// a method of the collection, such as `removeAt(0)` in a loop that
/// drains it, or hands it on, is not judged. An index is reported where it
/// is an integer literal.
///
/// A violation covers the index expression.
final class ConstantIndexInIndexedLoop extends Rule {
  /// Creates the rule.
  const ConstantIndexInIndexedLoop();

  @override
  String get name => 'constant_index_in_indexed_loop';

  @override
  Tier get tier => Tier.advisory;

  @override
  RuleScope get scope => RuleScope.dart;

  @override
  Preset get lowestPreset => Preset.strict;

  @override
  String get message =>
      'This index is the same on every pass of the loop that counts through '
      'the collection, so the loop reads one element over and over.';

  @override
  String get howToFix =>
      "Index with the loop's variable, or take the element once before the "
      'loop.';

  @override
  List<Violation> violationsIn(ResolvedUnit unit, RuleParameters parameters) {
    final indexes = <IndexExpression>[];
    unit.unit.accept(_ConstantIndexes(indexes));
    return [for (final index in indexes) violationAt(unit, index)];
  }
}

/// Collects each constant index into the collection of an indexed loop.
final class _ConstantIndexes extends RecursiveAstVisitor<void> {
  _ConstantIndexes(this._indexes);

  final List<IndexExpression> _indexes;

  @override
  void visitForStatement(ForStatement node) {
    if (node.forLoopParts case ForPartsWithDeclarations(
      :final variables,
      :final condition?,
    ) when variables.variables.length == 1) {
      final counter = variables.variables.single.declaredFragment?.element;
      final collection = _boundingCollection(condition, counter);
      if (counter != null &&
          collection != null &&
          !mentions(node.body, counter.baseElement)) {
        final uses = _CollectionUses(collection);
        node.body.accept(uses);
        if (!uses.otherwiseUsed) _indexes.addAll(uses.constantIndexes);
      }
    }
    super.visitForStatement(node);
  }
}

/// The collection by whose `length` [condition] bounds [counter], or
/// `null` where it bounds it otherwise.
NameChain? _boundingCollection(Expression condition, Element? counter) {
  if (condition.unParenthesized case BinaryExpression(
    :final leftOperand,
    :final operator,
    :final rightOperand,
  ) when counter != null) {
    final variable = counter.baseElement;
    if (localNamedBy(leftOperand) == variable) {
      return _bound(rightOperand, operator.type, TokenType.LT, TokenType.LT_EQ);
    }
    if (localNamedBy(rightOperand) == variable) {
      return _bound(leftOperand, operator.type, TokenType.GT, TokenType.GT_EQ);
    }
  }
  return null;
}

/// The collection by whose `length` [bound] bounds the counter that the
/// comparison [operator] puts it against: [below] the length itself, or
/// [atMost] the length less one.
NameChain? _bound(
  Expression bound,
  TokenType operator,
  TokenType below,
  TokenType atMost,
) {
  if (operator == below) return _lengthOf(bound, 0);
  if (operator == atMost) return _lengthOf(bound, 1);
  return null;
}

/// The collection of which [expression] is the `length`, less [minus].
NameChain? _lengthOf(Expression expression, int minus) {
  var length = expression.unParenthesized;
  if (minus != 0) {
    if (length case BinaryExpression(
      :final leftOperand,
      :final operator,
      rightOperand: IntegerLiteral(:final value),
    ) when operator.type == TokenType.MINUS && value == minus) {
      length = leftOperand.unParenthesized;
    } else {
      return null;
    }
  }
  return switch (length) {
    PrefixedIdentifier(:final prefix, :final identifier)
        when identifier.name == 'length' =>
      NameChain.of(prefix),
    PropertyAccess(:final target?, :final propertyName, :final operator)
        when propertyName.name == 'length' &&
            operator.type == TokenType.PERIOD =>
      NameChain.of(target),
    _ => null,
  };
}

/// Finds the constant indexes into one collection, and whether the
/// collection is used other than to index it or to read its `length`.
final class _CollectionUses extends GeneralizingAstVisitor<void> {
  _CollectionUses(this._collection);

  final NameChain _collection;

  final List<IndexExpression> constantIndexes = [];

  bool otherwiseUsed = false;

  @override
  void visitExpression(Expression node) {
    final chain = NameChain.of(node);
    if (chain != null && chain.isSameAs(_collection)) {
      _judgeUse(node);
      return;
    }
    super.visitExpression(node);
  }

  void _judgeUse(Expression use) {
    final parent = use.parent;
    switch (parent) {
      case IndexExpression(:final target, :final index)
          when identical(target, use):
        if (index.unParenthesized is IntegerLiteral) {
          constantIndexes.add(parent);
        }
        index.accept(this);
      case PrefixedIdentifier(:final identifier)
          when identifier.name == 'length':
        break;
      case PropertyAccess(:final propertyName)
          when propertyName.name == 'length':
        break;
      default:
        otherwiseUsed = true;
    }
  }
}
