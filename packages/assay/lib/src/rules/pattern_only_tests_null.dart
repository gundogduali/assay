import 'package:analysis_server_plugin/edit/change_builder/change_builder.dart';
import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/precedence.dart';
import 'package:analyzer/dart/ast/token.dart';
import 'package:analyzer/dart/ast/visitor.dart';
import 'package:analyzer/source/source_range.dart';
import 'package:assay/src/configuration/configuration.dart' show Preset;
import 'package:assay/src/rule_core/resolved_unit.dart';
import 'package:assay/src/rule_core/rule.dart';
import 'package:assay/src/rule_core/rule_fix.dart';
import 'package:assay/src/rule_core/rule_parameters.dart';
import 'package:assay/src/rule_core/tier.dart';
import 'package:assay/src/rule_core/violation.dart';
import 'package:assay/src/rules/list_item_deletion.dart';

/// Reports an if-case whose pattern only tests its value for null:
/// `if (value case != null)`, `if (value case _?)`, `if (value case ==
/// null)` and `if (value case null)`, which `value != null` and `value ==
/// null` say.
///
/// Such a pattern binds nothing and tests nothing else, and the
/// comparison promotes a local variable or a private final field just as
/// the pattern does, so the condition reads the same in the form every
/// reader knows. A wildcard with a keyword counts as one without
/// (`final _?`).
///
/// Not reported: a pattern that binds a name (`case final bound?`), that
/// tests a type as well (`case int _?`), that compares with anything but
/// the literal `null`, a case with a `when` clause, and the cases of a
/// switch, which have no comparison to become. In an `if` statement and
/// in an `if` element of a collection alike.
///
/// A violation covers the case clause. Its fix writes the comparison in
/// place of the value and its case clause, with the value in brackets
/// where it binds more loosely than a comparison, and is not offered
/// where a comment stands between the value and the end of the pattern.
final class PatternOnlyTestsNull extends Rule {
  /// Creates the rule.
  const PatternOnlyTestsNull();

  @override
  String get name => 'pattern_only_tests_null';

  @override
  Tier get tier => Tier.advisory;

  @override
  RuleScope get scope => RuleScope.dart;

  @override
  Preset get lowestPreset => Preset.recommended;

  @override
  String get message =>
      'This pattern only tests the value for null, which a comparison with '
      'null says plainly.';

  @override
  String get howToFix => "Compare the value with null using '!=' or '=='.";

  @override
  RuleFix get fix => const RuleFix(
    description: 'Compare with null',
    write: _rewrite,
    isAvailableAt: _isRewritable,
  );

  @override
  List<Violation> violationsIn(ResolvedUnit unit, RuleParameters parameters) {
    final clauses = <CaseClause>[];
    unit.unit.accept(_NullOnlyCases(clauses));
    return [for (final clause in clauses) violationAt(unit, clause)];
  }
}

/// Collects the case clause of each if-case that only tests for null.
final class _NullOnlyCases extends RecursiveAstVisitor<void> {
  _NullOnlyCases(this._clauses);

  final List<CaseClause> _clauses;

  @override
  void visitIfStatement(IfStatement node) {
    _add(node.caseClause);
    super.visitIfStatement(node);
  }

  @override
  void visitIfElement(IfElement node) {
    _add(node.caseClause);
    super.visitIfElement(node);
  }

  void _add(CaseClause? clause) {
    if (clause != null && _comparisonOf(clause) != null) _clauses.add(clause);
  }
}

/// The operator of the comparison with null that the pattern of [clause]
/// amounts to, `!=` or `==`, or `null` where it does more than that.
String? _comparisonOf(CaseClause clause) {
  final guarded = clause.guardedPattern;
  if (guarded.whenClause != null) return null;
  return switch (guarded.pattern.unParenthesized) {
    RelationalPattern(:final operator, :final operand)
        when operand.unParenthesized is NullLiteral &&
            (operator.type == TokenType.BANG_EQ ||
                operator.type == TokenType.EQ_EQ) =>
      operator.lexeme,
    NullCheckPattern(:final pattern) when _isUntypedWildcard(pattern) => '!=',
    ConstantPattern(:final constKeyword, :final expression)
        when constKeyword == null && expression is NullLiteral =>
      '==',
    _ => null,
  };
}

/// Whether [pattern] is a wildcard without a type, with a keyword or
/// without.
bool _isUntypedWildcard(DartPattern pattern) =>
    switch (pattern.unParenthesized) {
      WildcardPattern(type: null) => true,
      _ => false,
    };

/// The value that the if-case of [clause] matches.
Expression? _valueOf(CaseClause clause) => switch (clause.parent) {
  IfStatement(:final expression) => expression,
  IfElement(:final expression) => expression,
  _ => null,
};

/// The case clause of the violation at [site] with its value and its
/// operator, or `null` where it is no such clause or a comment stands
/// between the value and the end of the clause.
(CaseClause, Expression, String)? _clauseAt(FixSite site) {
  final node = site.unit.unit.nodeCovering(
    offset: site.offset,
    length: site.length,
  );
  if (node is! CaseClause || node.offset != site.offset) return null;
  final operator = _comparisonOf(node);
  final value = _valueOf(node);
  if (operator == null || value == null) return null;
  final range = SourceRange(value.offset, node.end - value.offset);
  return hasCommentInside(range, value.beginToken)
      ? null
      : (node, value, operator);
}

bool _isRewritable(FixSite site) => _clauseAt(site) != null;

void _rewrite(FixSite site, DartFileEditBuilder builder) {
  if (_clauseAt(site) case (final clause, final value, final operator)) {
    final text = site.unit.content.substring(value.offset, value.end);
    final operand = value.precedence > Precedence.equality ? text : '($text)';
    builder.addSimpleReplacement(
      SourceRange(value.offset, clause.end - value.offset),
      '$operand $operator null',
    );
  }
}
