import 'package:analysis_server_plugin/edit/change_builder/change_builder.dart';
import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/visitor.dart';
import 'package:assay/src/configuration/configuration.dart' show Preset;
import 'package:assay/src/rule_core/resolved_unit.dart';
import 'package:assay/src/rule_core/rule.dart';
import 'package:assay/src/rule_core/rule_fix.dart';
import 'package:assay/src/rule_core/rule_parameters.dart';
import 'package:assay/src/rule_core/tier.dart';
import 'package:assay/src/rule_core/violation.dart';
import 'package:assay/src/rules/statement_unwrapping.dart';

/// Reports `extends Object` on a class, and `on Object` on a mixin, where
/// `Object` is the class of `dart:core`: every class extends it and every
/// mixin can be applied to it without saying so.
///
/// The bound of a type parameter, `<T extends Object?>`, is not reported,
/// although no bound means much the same: where a type argument is left
/// out, a type parameter without a bound becomes `dynamic`, and one with
/// that bound `Object?`, which the analyzer checks every use of. A class
/// of the name `Object` of the code's own is not `dart:core`'s.
///
/// A violation covers the clause. Its fix deletes it, where no comment
/// stands in it.
final class ExtendsObjectWrittenOut extends Rule {
  /// Creates the rule.
  const ExtendsObjectWrittenOut();

  @override
  String get name => 'extends_object_written_out';

  @override
  Tier get tier => Tier.advisory;

  @override
  RuleScope get scope => RuleScope.dart;

  @override
  Preset get lowestPreset => Preset.recommended;

  @override
  String get message =>
      'Every class extends Object already, so this clause says nothing.';

  @override
  String get howToFix => 'Delete the clause.';

  @override
  RuleFix get fix => const RuleFix(
    description: 'Delete the clause',
    write: _delete,
    isAvailableAt: _isDeletable,
  );

  @override
  List<Violation> violationsIn(ResolvedUnit unit, RuleParameters parameters) {
    final clauses = <AstNode>[];
    unit.unit.accept(_ObjectClauses(clauses));
    return [for (final clause in clauses) violationAt(unit, clause)];
  }
}

/// Collects each clause that names `Object` alone as what a class extends
/// or a mixin is applied to.
final class _ObjectClauses extends RecursiveAstVisitor<void> {
  _ObjectClauses(this._clauses);

  final List<AstNode> _clauses;

  @override
  void visitExtendsClause(ExtendsClause node) {
    if (_namesObjectAlone(node)) _clauses.add(node);
    super.visitExtendsClause(node);
  }

  @override
  void visitMixinOnClause(MixinOnClause node) {
    if (_namesObjectAlone(node)) _clauses.add(node);
    super.visitMixinOnClause(node);
  }
}

/// Whether [clause] is an `extends` or an `on` clause that names the
/// `Object` of `dart:core` and nothing else.
bool _namesObjectAlone(AstNode clause) {
  final named = switch (clause) {
    ExtendsClause(:final superclass) => [superclass],
    MixinOnClause(:final superclassConstraints) => superclassConstraints,
    _ => const <NamedType>[],
  };
  return named.length == 1 &&
      named.single.question == null &&
      (named.single.type?.isDartCoreObject ?? false);
}

/// The clause of the violation at [site], or `null` where there is none
/// to delete.
AstNode? _clauseAt(FixSite site) {
  final node = site.unit.unit.nodeCovering(
    offset: site.offset,
    length: site.length,
  );
  return switch (node) {
    final AstNode clause
        when (clause is ExtendsClause || clause is MixinOnClause) &&
            clause.offset == site.offset &&
            _namesObjectAlone(clause) &&
            !hasCommentBetween(clause.beginToken, clause.endToken) =>
      clause,
    _ => null,
  };
}

bool _isDeletable(FixSite site) => _clauseAt(site) != null;

void _delete(FixSite site, DartFileEditBuilder builder) {
  if (_clauseAt(site) case final clause?) {
    builder.addDeletion(rangeTakingOut(clause));
  }
}
