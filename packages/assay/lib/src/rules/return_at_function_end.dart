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

/// Reports a `return;` without a value that is the last statement of the
/// body of a function, a method, a constructor or a function literal:
/// the body ends there anyway, so it returns the same without it.
///
/// A `return;` that ends a block inside the body, of an `if`, a loop or a
/// `try`, is not reported: there it leaves early, which is what it is for.
/// Nor is one that is the only statement of the body, which says that the
/// function does nothing on purpose, nor one after a statement that always
/// leaves, which the analyzer reports as dead code.
///
/// A violation covers the statement. Its fix deletes it, where no comment
/// stands before it or after it on its line.
final class ReturnAtFunctionEnd extends Rule {
  /// Creates the rule.
  const ReturnAtFunctionEnd();

  @override
  String get name => 'return_at_function_end';

  @override
  Tier get tier => Tier.advisory;

  @override
  RuleScope get scope => RuleScope.dart;

  @override
  Preset get lowestPreset => Preset.recommended;

  @override
  String get message =>
      'The function ends right after this return, so it returns the same '
      'without it.';

  @override
  String get howToFix => 'Delete the `return`.';

  @override
  RuleFix get fix => const RuleFix(
    description: 'Delete the return',
    write: _delete,
    isAvailableAt: _isDeletable,
  );

  @override
  List<Violation> violationsIn(ResolvedUnit unit, RuleParameters parameters) {
    final statements = <ReturnStatement>[];
    unit.unit.accept(_LastReturns(statements));
    return [for (final statement in statements) violationAt(unit, statement)];
  }
}

/// Collects each `return;` that ends the body of its function.
final class _LastReturns extends RecursiveAstVisitor<void> {
  _LastReturns(this._statements);

  final List<ReturnStatement> _statements;

  @override
  void visitReturnStatement(ReturnStatement node) {
    if (_endsItsFunction(node)) _statements.add(node);
    super.visitReturnStatement(node);
  }
}

/// Whether [node] is a `return;` and the last of several statements of
/// the body of its function.
bool _endsItsFunction(ReturnStatement node) {
  final body = node.parent;
  if (node.expression != null ||
      body is! Block ||
      body.parent is! BlockFunctionBody ||
      body.statements.length < 2 ||
      body.statements.last != node) {
    return false;
  }
  return !alwaysLeaves(body.statements[body.statements.length - 2]);
}

/// The statement of the violation at [site], or `null` where there is none
/// to delete.
ReturnStatement? _statementAt(FixSite site) {
  final node = site.unit.unit.nodeCovering(
    offset: site.offset,
    length: site.length,
  );
  return node is ReturnStatement &&
          node.offset == site.offset &&
          isDeletableAlone(node, site.unit.content) &&
          _endsItsFunction(node)
      ? node
      : null;
}

bool _isDeletable(FixSite site) => _statementAt(site) != null;

void _delete(FixSite site, DartFileEditBuilder builder) {
  if (_statementAt(site) case final statement?) {
    builder.addDeletion(rangeTakingOut(statement));
  }
}
