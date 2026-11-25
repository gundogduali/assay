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

/// Reports a `continue` that is the last statement of the body of the
/// loop it continues: nothing is left there for it to skip, so the next
/// pass starts the same without it.
///
/// A `continue` with a label is reported only where the label names that
/// same loop. One that ends a block inside the body, of an `if` or of a
/// case of a `switch`, is not reported: there it skips what follows the
/// block, or the code after the `switch`. Nor is a `continue` that is the
/// only statement of the body, which some write as the body of a loop that
/// does all its work in its header.
///
/// A violation covers the statement. Its fix deletes it, where no comment
/// stands before it or after it on its line.
final class ContinueAtLoopEnd extends Rule {
  /// Creates the rule.
  const ContinueAtLoopEnd();

  @override
  String get name => 'continue_at_loop_end';

  @override
  Tier get tier => Tier.advisory;

  @override
  RuleScope get scope => RuleScope.dart;

  @override
  Preset get lowestPreset => Preset.recommended;

  @override
  String get message =>
      'Nothing follows this continue in the body of its loop, so it skips '
      'nothing.';

  @override
  String get howToFix => 'Delete the `continue`.';

  @override
  RuleFix get fix => const RuleFix(
    description: 'Delete the continue',
    write: _delete,
    isAvailableAt: _isDeletable,
  );

  @override
  List<Violation> violationsIn(ResolvedUnit unit, RuleParameters parameters) {
    final statements = <ContinueStatement>[];
    unit.unit.accept(_LastContinues(statements));
    return [for (final statement in statements) violationAt(unit, statement)];
  }
}

/// Collects each `continue` that ends the body of the loop it continues.
final class _LastContinues extends RecursiveAstVisitor<void> {
  _LastContinues(this._statements);

  final List<ContinueStatement> _statements;

  @override
  void visitContinueStatement(ContinueStatement node) {
    if (_endsItsLoop(node)) _statements.add(node);
    super.visitContinueStatement(node);
  }
}

/// Whether [node] is the last of several statements of the body of the
/// loop it continues.
bool _endsItsLoop(ContinueStatement node) {
  final body = node.parent;
  if (body is! Block ||
      body.statements.length < 2 ||
      body.statements.last != node) {
    return false;
  }
  final loop = body.parent;
  final ownBody = switch (loop) {
    ForStatement(:final body) ||
    WhileStatement(:final body) ||
    DoStatement(:final body) => body,
    _ => null,
  };
  return ownBody == body && (node.label == null || node.target == loop);
}

/// The statement of the violation at [site], or `null` where there is none
/// to delete.
ContinueStatement? _statementAt(FixSite site) {
  final node = site.unit.unit.nodeCovering(
    offset: site.offset,
    length: site.length,
  );
  return node is ContinueStatement &&
          node.offset == site.offset &&
          isDeletableAlone(node, site.unit.content) &&
          _endsItsLoop(node)
      ? node
      : null;
}

bool _isDeletable(FixSite site) => _statementAt(site) != null;

void _delete(FixSite site, DartFileEditBuilder builder) {
  if (_statementAt(site) case final statement?) {
    builder.addDeletion(rangeTakingOut(statement));
  }
}
