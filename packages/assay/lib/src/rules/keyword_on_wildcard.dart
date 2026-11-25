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

/// Reports `var` or `final` on a wildcard of a pattern: `case final _:`,
/// `if (value case var _)`, `Point(x: final int _)`. A wildcard binds no
/// variable, so there is nothing for the keyword to make final or to give
/// a type to; `_` and `int _` match the same.
///
/// The loop variable of `for (final _ in items)` and a declaration such as
/// `final _ = start();` are no patterns and are not reported.
///
/// A violation covers the keyword. Its fix deletes it with the space after
/// it, where no comment stands between the keyword and what follows.
final class KeywordOnWildcard extends Rule {
  /// Creates the rule.
  const KeywordOnWildcard();

  @override
  String get name => 'keyword_on_wildcard';

  @override
  Tier get tier => Tier.advisory;

  @override
  RuleScope get scope => RuleScope.dart;

  @override
  Preset get lowestPreset => Preset.recommended;

  @override
  String get message =>
      'This wildcard binds nothing, so the keyword before it says nothing.';

  @override
  String get howToFix => "Delete the 'var' or 'final' before the wildcard.";

  @override
  RuleFix get fix => const RuleFix(
    description: 'Delete the keyword',
    write: _delete,
    isAvailableAt: _isDeletable,
  );

  @override
  List<Violation> violationsIn(ResolvedUnit unit, RuleParameters parameters) {
    final keywords = <Token>[];
    unit.unit.accept(_WildcardKeywords(keywords));
    return [for (final keyword in keywords) violationAt(unit, keyword)];
  }
}

/// Collects the keyword of each wildcard pattern that has one.
final class _WildcardKeywords extends RecursiveAstVisitor<void> {
  _WildcardKeywords(this._keywords);

  final List<Token> _keywords;

  @override
  void visitWildcardPattern(WildcardPattern node) {
    if (node.keyword case final keyword?) _keywords.add(keyword);
    super.visitWildcardPattern(node);
  }
}

/// What a fix deletes at the violation at [site]: the keyword and the
/// space after it, or `null` where nothing can be deleted there.
SourceRange? _deletionAt(FixSite site) {
  final node = site.unit.unit.nodeCovering(offset: site.offset);
  final keyword = node?.thisOrAncestorOfType<WildcardPattern>()?.keyword;
  final next = keyword?.next;
  return keyword != null &&
          next != null &&
          keyword.offset == site.offset &&
          next.precedingComments == null
      ? SourceRange(keyword.offset, next.offset - keyword.offset)
      : null;
}

bool _isDeletable(FixSite site) => _deletionAt(site) != null;

void _delete(FixSite site, DartFileEditBuilder builder) {
  if (_deletionAt(site) case final range?) builder.addDeletion(range);
}
