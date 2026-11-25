import 'package:analysis_server_plugin/edit/change_builder/change_builder.dart';
import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/visitor.dart';
import 'package:analyzer/source/source_range.dart';
import 'package:assay/src/configuration/configuration.dart' show Preset;
import 'package:assay/src/rule_core/resolved_unit.dart';
import 'package:assay/src/rule_core/rule.dart';
import 'package:assay/src/rule_core/rule_fix.dart';
import 'package:assay/src/rule_core/rule_parameters.dart';
import 'package:assay/src/rule_core/tier.dart';
import 'package:assay/src/rule_core/violation.dart';
import 'package:assay/src/rules/statement_unwrapping.dart';

/// Reports the last `catch` clause of a `try` where all it does is
/// `rethrow`: the error goes on with its stack trace exactly as it would
/// without the clause.
///
/// A clause before another is not reported, as in
/// `on FormatException { rethrow; } catch (error) { … }`: there it keeps
/// the clauses after it from catching that error. A `finally` makes no
/// difference, since it runs either way.
///
/// A violation covers the clause. Its fix deletes it where another clause
/// or a `finally` stays. Where it is the only clause and there is no
/// `finally`, the whole `try` does nothing, and the fix writes the
/// statements of its body in its place, where it stands among the
/// statements of a block, its body declares nothing on its own level and
/// no string of it spans lines. No fix deletes a comment.
final class CatchOnlyRethrows extends Rule {
  /// Creates the rule.
  const CatchOnlyRethrows();

  @override
  String get name => 'catch_only_rethrows';

  @override
  Tier get tier => Tier.advisory;

  @override
  RuleScope get scope => RuleScope.dart;

  @override
  Preset get lowestPreset => Preset.recommended;

  @override
  String get message =>
      'This catch only rethrows, so the error goes on exactly as it would '
      'without it.';

  @override
  String get howToFix => 'Delete the catch clause, or handle the error in it.';

  @override
  RuleFix get fix => const RuleFix(
    description: 'Delete the catch clause',
    write: _delete,
    isAvailableAt: _isDeletable,
  );

  @override
  List<Violation> violationsIn(ResolvedUnit unit, RuleParameters parameters) {
    final clauses = <CatchClause>[];
    unit.unit.accept(_RethrowingClauses(clauses));
    return [for (final clause in clauses) violationAt(unit, clause)];
  }
}

/// Collects each last `catch` clause that only rethrows.
final class _RethrowingClauses extends RecursiveAstVisitor<void> {
  _RethrowingClauses(this._clauses);

  final List<CatchClause> _clauses;

  @override
  void visitTryStatement(TryStatement node) {
    if (node.catchClauses case [..., final last] when _onlyRethrows(last)) {
      _clauses.add(last);
    }
    super.visitTryStatement(node);
  }
}

/// Whether the body of [clause] is `rethrow;` and nothing else.
bool _onlyRethrows(CatchClause clause) => switch (clause.body.statements) {
  [ExpressionStatement(expression: RethrowExpression())] => true,
  _ => false,
};

/// The edit that takes the clause of the violation at [site] out, as the
/// range it replaces and the text it writes there; `null` where there is
/// none.
(SourceRange, String)? _editAt(FixSite site) {
  final node = site.unit.unit.nodeCovering(
    offset: site.offset,
    length: site.length,
  );
  final statement = node?.parent;
  if (node is! CatchClause ||
      node.offset != site.offset ||
      statement is! TryStatement ||
      statement.catchClauses.last != node ||
      !_onlyRethrows(node) ||
      hasCommentBetween(node.beginToken, node.endToken)) {
    return null;
  }
  if (statement.catchClauses.length > 1 || statement.finallyBlock != null) {
    return (rangeTakingOut(node), '');
  }
  return _bodyInPlaceOf(statement, site.unit.content);
}

/// The edit that writes the statements of the body of [statement], a `try`
/// whose one clause only rethrows, in its place in [content]; `null` where
/// they cannot stand there.
(SourceRange, String)? _bodyInPlaceOf(TryStatement statement, String content) {
  final body = statement.body;
  if (!standsAmongStatements(statement) ||
      body.beginToken.precedingComments != null) {
    return null;
  }
  final lifted = liftedStatements(body, statement, content);
  return lifted == null
      ? null
      : (SourceRange(statement.offset, statement.length), lifted);
}

bool _isDeletable(FixSite site) => _editAt(site) != null;

void _delete(FixSite site, DartFileEditBuilder builder) {
  if (_editAt(site) case (final range, final text)) {
    builder.addSimpleReplacement(range, text);
  }
}
