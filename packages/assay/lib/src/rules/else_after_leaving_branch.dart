import 'package:analysis_server_plugin/edit/change_builder/change_builder.dart';
import 'package:analyzer/dart/ast/ast.dart';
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
import 'package:assay/src/rules/source_lines.dart';
import 'package:assay/src/rules/statement_unwrapping.dart';

/// Reports the `else` of an `if` whose first branch always leaves: it
/// returns, throws, rethrows, or breaks or continues a loop without a
/// label, on its own level or in an `if` whose branches both do. The
/// code of the `else` runs only where the first branch did not, so it
/// can stand after the `if`, one level less deep.
///
/// An `else` that always leaves as well is not reported:
/// `if (ready) { return start(); } else { return wait(); }` is one choice
/// between two ways out, which reads as one, as a conditional expression
/// does.
///
/// A branch that may complete is not one that leaves: a `return` in a
/// `try` whose `catch` goes on, a loop, a `switch`, or a jump with a
/// label, which may land right after the `if`. An `else if` is not
/// reported, nor an `if` that is itself the `else` of another, since a
/// chain of cases reads as one; nor is an `if` that is not among the
/// statements of a block or a case, nor an empty `else`, which
/// `empty_block` reports.
///
/// A violation covers the `else`. Its fix lifts the code of the `else`
/// out to after the `if`, where that code declares nothing on its own
/// level, no string of it spans lines and no comment stands between the
/// first branch and that code.
final class ElseAfterLeavingBranch extends Rule {
  /// Creates the rule.
  const ElseAfterLeavingBranch();

  @override
  String get name => 'else_after_leaving_branch';

  @override
  Tier get tier => Tier.advisory;

  @override
  RuleScope get scope => RuleScope.dart;

  @override
  Preset get lowestPreset => Preset.strict;

  @override
  String get message =>
      'The first branch of this if always leaves, so the else only adds a '
      'level of nesting.';

  @override
  String get howToFix => 'Write the code of the else after the if, without it.';

  @override
  RuleFix get fix => const RuleFix(
    description: 'Lift the code of the else out',
    write: _lift,
    isAvailableAt: _isLiftable,
  );

  @override
  List<Violation> violationsIn(ResolvedUnit unit, RuleParameters parameters) {
    final keywords = <Token>[];
    unit.unit.accept(_NeedlessElses(keywords));
    return [for (final keyword in keywords) violationAt(unit, keyword)];
  }
}

/// Collects the `else` of each `if` whose first branch always leaves.
final class _NeedlessElses extends RecursiveAstVisitor<void> {
  _NeedlessElses(this._keywords);

  final List<Token> _keywords;

  @override
  void visitIfStatement(IfStatement node) {
    if (node.elseKeyword case final keyword? when _hasNeedlessElse(node)) {
      _keywords.add(keyword);
    }
    super.visitIfStatement(node);
  }
}

/// Whether the `else` of [node] follows a branch that always leaves and
/// can stand after it.
bool _hasNeedlessElse(IfStatement node) {
  final otherwise = node.elseStatement;
  return otherwise != null &&
      otherwise is! IfStatement &&
      !(otherwise is Block && otherwise.statements.isEmpty) &&
      standsAmongStatements(node) &&
      alwaysLeaves(node.thenStatement) &&
      !alwaysLeaves(otherwise);
}

/// The `if` of the violation at [site] with the text that takes the place
/// of its `else`, or `null` where it cannot be lifted out.
(IfStatement, String)? _liftAt(FixSite site) {
  final node = site.unit.unit.nodeCovering(
    offset: site.offset,
    length: site.length,
  );
  if (node is! IfStatement) return null;
  final IfStatement(:elseKeyword, elseStatement: otherwise) = node;
  if (elseKeyword == null ||
      otherwise == null ||
      elseKeyword.offset != site.offset ||
      !_hasNeedlessElse(node) ||
      hasCommentBetween(elseKeyword, otherwise.beginToken)) {
    return null;
  }
  final content = site.unit.content;
  final lifted = liftedStatements(otherwise, node, content);
  final indentation = indentationAt(content, node.offset);
  if (lifted == null || indentation == null) return null;
  return (node, '${lineBreakOf(content)}$indentation$lifted');
}

bool _isLiftable(FixSite site) => _liftAt(site) != null;

void _lift(FixSite site, DartFileEditBuilder builder) {
  if (_liftAt(site) case (final node, final text)) {
    final start = node.thenStatement.end;
    builder.addSimpleReplacement(SourceRange(start, node.end - start), text);
  }
}
