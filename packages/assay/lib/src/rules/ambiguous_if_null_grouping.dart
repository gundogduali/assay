import 'package:analysis_server_plugin/edit/change_builder/change_builder.dart';
import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/token.dart';
import 'package:analyzer/dart/ast/visitor.dart';
import 'package:assay/src/configuration/configuration.dart';
import 'package:assay/src/rule_core/resolved_unit.dart';
import 'package:assay/src/rule_core/rule.dart';
import 'package:assay/src/rule_core/rule_fix.dart';
import 'package:assay/src/rule_core/rule_parameters.dart';
import 'package:assay/src/rule_core/tier.dart';
import 'package:assay/src/rule_core/violation.dart';

/// Reports each `??` whose grouping is not the one the line suggests,
/// because `??` binds more loosely than what stands beside it.
///
/// There are two cases. A cascade on a `??` without parentheses applies to
/// the result of the whole `??`: `cached ?? Builder()..add(item)` adds to
/// `cached` as well, where it reads as if only the new builder were
/// changed. And an arithmetic, shift or bitwise operator after `??` binds
/// before it: `count ?? 0 + 1` is `count ?? (0 + 1)`, and adds nothing to
/// `count`.
///
/// A chain of `??`, `a ?? b ?? c`, reads as it binds and is not reported,
/// and neither is an operand in parentheses. A comparison, a logical
/// operator, `is` and `as` after `??`, `enabled ?? mode == Mode.on`, give a
/// `bool` or another type than the operands, so the other grouping would
/// not mean the same kind of value, and they are left alone.
///
/// A violation covers the `??` operation. Its fix writes the parentheses
/// that the code already has, so that it reads as it runs; where the other
/// grouping was meant, the parentheses are to be moved by hand.
final class AmbiguousIfNullGrouping extends Rule {
  /// Creates the rule.
  const AmbiguousIfNullGrouping();

  @override
  String get name => 'ambiguous_if_null_grouping';

  @override
  Tier get tier => Tier.advisory;

  @override
  RuleScope get scope => RuleScope.dart;

  @override
  Preset get lowestPreset => Preset.strict;

  @override
  String get message =>
      "This '??' groups otherwise than the line reads: a cascade after it, "
      'or an operator in its right operand, applies before the reader '
      'expects.';

  @override
  String get howToFix =>
      'Put parentheses around the part that belongs together, around the '
      "'??' or around its right operand.";

  @override
  RuleFix get fix => const RuleFix(
    description: 'Write the parentheses of the grouping in effect',
    write: _parenthesize,
  );

  @override
  List<Violation> violationsIn(ResolvedUnit unit, RuleParameters parameters) {
    final operations = <BinaryExpression>[];
    unit.unit.accept(_AmbiguousGroupingCollector(operations));
    return [for (final operation in operations) violationAt(unit, operation)];
  }
}

/// Collects each `??` whose grouping is not the one the line suggests.
final class _AmbiguousGroupingCollector extends RecursiveAstVisitor<void> {
  _AmbiguousGroupingCollector(this._operations);

  final List<BinaryExpression> _operations;

  @override
  void visitBinaryExpression(BinaryExpression node) {
    if (_isCascaded(node) || _rightOperandBindsFirst(node) != null) {
      _operations.add(node);
    }
    super.visitBinaryExpression(node);
  }
}

bool _isIfNull(Expression expression) =>
    expression is BinaryExpression &&
    expression.operator.type == TokenType.QUESTION_QUESTION;

/// Whether [node] is a `??` that a cascade applies to without parentheses.
bool _isCascaded(BinaryExpression node) {
  final parent = node.parent;
  return _isIfNull(node) &&
      parent is CascadeExpression &&
      identical(parent.target, node);
}

/// The right operand of the `??` [node] when it is an arithmetic, shift or
/// bitwise operation without parentheses, which binds before the `??`;
/// `null` otherwise.
///
/// Such an operation gives a value of the type of its operands, so the
/// grouping the line suggests, `(a ?? b) + 1`, would compile as well and
/// is easily taken for the one in effect. A comparison, a logical operator,
/// `is` and `as` after `??` give another type, and are left alone.
Expression? _rightOperandBindsFirst(BinaryExpression node) {
  if (!_isIfNull(node)) return null;
  final right = node.rightOperand;
  return right is BinaryExpression &&
          _valueOperators.contains(right.operator.type)
      ? right
      : null;
}

/// The operators that bind before `??` and give a value of the type of
/// their operands.
const Set<TokenType> _valueOperators = {
  TokenType.PLUS,
  TokenType.MINUS,
  TokenType.STAR,
  TokenType.SLASH,
  TokenType.TILDE_SLASH,
  TokenType.PERCENT,
  TokenType.LT_LT,
  TokenType.GT_GT,
  TokenType.GT_GT_GT,
  TokenType.AMPERSAND,
  TokenType.BAR,
  TokenType.CARET,
};

void _parenthesize(FixSite site, DartFileEditBuilder builder) {
  final node = site.unit.unit.nodeCovering(
    offset: site.offset,
    length: site.length,
  );
  if (node is! BinaryExpression) return;
  final parts = [?_rightOperandBindsFirst(node), if (_isCascaded(node)) node];
  for (final part in parts) {
    builder
      ..addSimpleInsertion(part.offset, '(')
      ..addSimpleInsertion(part.end, ')');
  }
}
