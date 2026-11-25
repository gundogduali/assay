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
import 'package:assay/src/rules/list_item_deletion.dart';

/// Reports a spread of a collection literal without elements, `...[]`,
/// `...<int>{}`, `...const []`, or of `null` with `...?`: it adds no
/// element to the collection it stands in.
///
/// Only a literal counts, not a value that may be empty at run time, nor
/// `List.empty()`.
///
/// A violation covers the spread. Its fix deletes it, with its comma, and
/// an `else ...[]` with its `else`, where the collection the spread stands
/// in has written type arguments and no comment stands in what it
/// deletes. Without them, the empty spread takes part in inferring the
/// type of the collection, `[1, ...[]]` is a `List<dynamic>` and `[1]` a
/// `List<int>`, and deleting it would change the type; a spread that is
/// the first branch of an `if` element, or the body of a `for` element,
/// has no fix either.
final class SpreadOfEmptyCollection extends Rule {
  /// Creates the rule.
  const SpreadOfEmptyCollection();

  @override
  String get name => 'spread_of_empty_collection';

  @override
  Tier get tier => Tier.advisory;

  @override
  RuleScope get scope => RuleScope.dart;

  @override
  Preset get lowestPreset => Preset.recommended;

  @override
  String get message =>
      'This spread adds no element: what it spreads is empty.';

  @override
  String get howToFix => 'Delete the spread.';

  @override
  RuleFix get fix => const RuleFix(
    description: 'Delete the spread',
    write: _delete,
    isAvailableAt: _isDeletable,
  );

  @override
  List<Violation> violationsIn(ResolvedUnit unit, RuleParameters parameters) {
    final spreads = <SpreadElement>[];
    unit.unit.accept(_EmptySpreads(spreads));
    return [for (final spread in spreads) violationAt(unit, spread)];
  }
}

/// Collects each spread of an empty literal.
final class _EmptySpreads extends RecursiveAstVisitor<void> {
  _EmptySpreads(this._spreads);

  final List<SpreadElement> _spreads;

  @override
  void visitSpreadElement(SpreadElement node) {
    if (_spreadsNothing(node)) _spreads.add(node);
    super.visitSpreadElement(node);
  }
}

/// Whether [node] spreads a literal that holds no element.
bool _spreadsNothing(SpreadElement node) =>
    switch (node.expression.unParenthesized) {
      ListLiteral(:final elements) => elements.isEmpty,
      SetOrMapLiteral(:final elements) => elements.isEmpty,
      NullLiteral() => node.isNullAware,
      _ => false,
    };

/// What a fix deletes for the violation at [site], or `null` where it
/// deletes nothing.
SourceRange? _deletionAt(FixSite site) {
  final node = site.unit.unit.nodeCovering(
    offset: site.offset,
    length: site.length,
  );
  if (node is! SpreadElement ||
      node.offset != site.offset ||
      !_spreadsNothing(node)) {
    return null;
  }
  final range = _rangeOf(node);
  final first = node.parent?.beginToken;
  return range == null || first == null || hasCommentInside(range, first)
      ? null
      : range;
}

/// What deleting [spread] takes out: the spread with its comma where it
/// is an element of a typed literal, the `else` with the spread where it
/// is the second branch of an `if` element of one; `null` elsewhere.
SourceRange? _rangeOf(SpreadElement spread) {
  final parent = spread.parent;
  if (parent is IfElement && parent.elseElement == spread) {
    final keyword = parent.elseKeyword;
    final before = keyword?.previous;
    if (before == null || !_isOfTypedLiteral(parent)) return null;
    return SourceRange(before.end, spread.end - before.end);
  }
  if (!_isOfTypedLiteral(spread)) return null;
  return rangeTakingOutItem(spread);
}

/// Whether [element] is an element of a list, set or map literal with
/// written type arguments.
bool _isOfTypedLiteral(CollectionElement element) => switch (element.parent) {
  ListLiteral(:final typeArguments) => typeArguments != null,
  SetOrMapLiteral(:final typeArguments) => typeArguments != null,
  _ => false,
};

bool _isDeletable(FixSite site) => _deletionAt(site) != null;

void _delete(FixSite site, DartFileEditBuilder builder) {
  if (_deletionAt(site) case final range?) builder.addDeletion(range);
}
