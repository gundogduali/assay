import 'package:analysis_server_plugin/edit/change_builder/change_builder.dart';
import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/precedence.dart';
import 'package:analyzer/dart/ast/token.dart';
import 'package:analyzer/dart/ast/visitor.dart';
import 'package:analyzer/dart/element/nullability_suffix.dart';
import 'package:analyzer/source/source_range.dart';
import 'package:assay/src/configuration/configuration.dart' show Preset;
import 'package:assay/src/rule_core/resolved_unit.dart';
import 'package:assay/src/rule_core/rule.dart';
import 'package:assay/src/rule_core/rule_fix.dart';
import 'package:assay/src/rule_core/rule_parameters.dart';
import 'package:assay/src/rule_core/tier.dart';
import 'package:assay/src/rule_core/violation.dart';
import 'package:assay/src/rules/statement_unwrapping.dart';
import 'package:assay/src/rules/substituted_text.dart';

/// Reports a `!` that the expression it negates can take in: `!!ready`
/// is `ready`, `!(a == b)` is `a != b`, `!(a != b)` is `a == b`, and
/// `!(value is! T)` is `value is T`. Each pair means the same by the
/// language itself.
///
/// `!(value is T)` is left to the SDK's lint `prefer_is_not_operator`,
/// which the presets switch on. A double `!` is reported only on a `bool`
/// that cannot be null: on a `dynamic` value the first `!` checks that it
/// is a `bool` at all. A negated comparison of order, `!(ratio < 1)`, is
/// not reported, since for NaN both `ratio < 1` and `ratio >= 1` are
/// false; nor is a negated `&&` or `||`, whose other form says something
/// else in other words.
///
/// A violation covers the negation. Its fix writes it without the `!`, in
/// brackets where the place needs them, where no comment stands in the
/// negation.
final class FoldableNegation extends Rule {
  /// Creates the rule.
  const FoldableNegation();

  @override
  String get name => 'foldable_negation';

  @override
  Tier get tier => Tier.advisory;

  @override
  RuleScope get scope => RuleScope.dart;

  @override
  Preset get lowestPreset => Preset.recommended;

  @override
  String get message =>
      'This negation can be written into the expression it negates, which '
      'then reads as what it means.';

  @override
  String get howToFix =>
      'Write the expression without the `!`, with the opposite operator.';

  @override
  RuleFix get fix => const RuleFix(
    description: 'Write it without the negation',
    write: _fold,
    isAvailableAt: _isFoldable,
  );

  @override
  List<Violation> violationsIn(ResolvedUnit unit, RuleParameters parameters) {
    final negations = <PrefixExpression>[];
    unit.unit.accept(_FoldableNegations(negations));
    return [for (final negation in negations) violationAt(unit, negation)];
  }
}

/// Collects each negation that the expression it negates can take in.
final class _FoldableNegations extends RecursiveAstVisitor<void> {
  _FoldableNegations(this._negations);

  final List<PrefixExpression> _negations;

  @override
  void visitPrefixExpression(PrefixExpression node) {
    if (_folded(node, '') == null) {
      super.visitPrefixExpression(node);
      return;
    }
    _negations.add(node);
    // The inner `!` of `!!!ready` folds with the outer one, and is not
    // judged again.
    switch (node.operand) {
      case PrefixExpression(
        operator: Token(type: TokenType.BANG),
        :final operand,
      ):
        operand.accept(this);
      case final operand:
        operand.accept(this);
    }
  }
}

/// The text and the precedence of [node] without its `!`, written with
/// [content] as the text of the code, or `null` where it does not fold.
(String, Precedence)? _folded(PrefixExpression node, String content) {
  if (node.operator.type != TokenType.BANG) return null;
  String text(AstNode part) =>
      content.isEmpty ? '' : content.substring(part.offset, part.end);
  final operand = node.operand;
  if (operand is PrefixExpression &&
      operand.operator.type == TokenType.BANG &&
      _isPlainBool(operand.operand)) {
    return (text(operand.operand), operand.operand.precedence);
  }
  final inner = operand is ParenthesizedExpression ? operand.expression : null;
  return switch (inner) {
    BinaryExpression(:final operator, :final leftOperand, :final rightOperand)
        when operator.type == TokenType.EQ_EQ ||
            operator.type == TokenType.BANG_EQ =>
      (
        '${text(leftOperand)} '
            '${operator.type == TokenType.EQ_EQ ? '!=' : '=='} '
            '${text(rightOperand)}',
        Precedence.equality,
      ),
    IsExpression(:final expression, :final type, notOperator: _?) => (
      '${text(expression)} is ${text(type)}',
      Precedence.relational,
    ),
    _ => null,
  };
}

/// Whether [expression] is a `bool` that cannot be null.
bool _isPlainBool(Expression expression) {
  final type = expression.staticType;
  return type != null &&
      type.isDartCoreBool &&
      type.nullabilitySuffix == NullabilitySuffix.none;
}

/// The negation of the violation at [site], or `null` where there is none
/// to fold.
PrefixExpression? _negationAt(FixSite site) {
  final node = site.unit.unit.nodeCovering(
    offset: site.offset,
    length: site.length,
  );
  return node is PrefixExpression &&
          node.offset == site.offset &&
          node.length == site.length &&
          _folded(node, '') != null &&
          !hasCommentBetween(node.operand.beginToken, node.endToken)
      ? node
      : null;
}

bool _isFoldable(FixSite site) => _negationAt(site) != null;

void _fold(FixSite site, DartFileEditBuilder builder) {
  final node = _negationAt(site);
  final folded = node == null ? null : _folded(node, site.unit.content);
  if (node == null || folded == null) return;
  final (text, precedence) = folded;
  builder.addSimpleReplacement(
    SourceRange(node.offset, node.length),
    substitutedText(node, text, precedence),
  );
}
