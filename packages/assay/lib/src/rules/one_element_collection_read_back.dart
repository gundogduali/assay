import 'package:analysis_server_plugin/edit/change_builder/change_builder.dart';
import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/visitor.dart';
import 'package:analyzer/dart/element/element.dart';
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

/// Reports a list or set literal of one element that is built only to
/// give that element back: `[value].first`, `.last` or `.single` of it,
/// and a spread of it into another literal, `[...[value], ...others]`.
/// The element itself says the same and builds nothing.
///
/// A literal with type arguments, `<num>[count].first`, is not reported:
/// it gives the element a type of its own, which the element alone does
/// not have. Nor is a literal whose one element is a spread, an `if` or a
/// `for`, nor a spread with `...?`, nor a spread of a map.
///
/// A violation covers the reading of the element or the spread. Its fix
/// writes the element in its place, in brackets where the place needs
/// them, where no comment stands in what it replaces.
final class OneElementCollectionReadBack extends Rule {
  /// Creates the rule.
  const OneElementCollectionReadBack();

  @override
  String get name => 'one_element_collection_read_back';

  @override
  Tier get tier => Tier.advisory;

  @override
  RuleScope get scope => RuleScope.dart;

  @override
  Preset get lowestPreset => Preset.recommended;

  @override
  String get message =>
      'This builds a collection of one element only to take that element '
      'back out of it.';

  @override
  String get howToFix => 'Write the element itself.';

  @override
  RuleFix get fix => const RuleFix(
    description: 'Write the element itself',
    write: _writeElement,
    isAvailableAt: _hasElement,
  );

  @override
  List<Violation> violationsIn(ResolvedUnit unit, RuleParameters parameters) {
    final places = <AstNode>[];
    unit.unit.accept(_ReadBackElements(places));
    return [for (final place in places) violationAt(unit, place)];
  }
}

/// Collects each reading or spread that gives back the one element of a
/// literal.
final class _ReadBackElements extends RecursiveAstVisitor<void> {
  _ReadBackElements(this._places);

  final List<AstNode> _places;

  @override
  void visitPropertyAccess(PropertyAccess node) {
    if (_elementReadBy(node) != null) _places.add(node);
    super.visitPropertyAccess(node);
  }

  @override
  void visitSpreadElement(SpreadElement node) {
    if (_elementSpreadBy(node) != null) _places.add(node);
    super.visitSpreadElement(node);
  }
}

/// The members that give back the one element of a list or a set.
const _elementReaders = {'first', 'last', 'single'};

/// The one element that [node] reads back from a literal, or `null`.
Expression? _elementReadBy(PropertyAccess node) {
  final element = node.propertyName.element;
  if (node.isCascaded ||
      node.operator.lexeme != '.' ||
      !_elementReaders.contains(node.propertyName.name) ||
      element is! PropertyAccessorElement ||
      !element.library.isDartCore) {
    return null;
  }
  return _onlyElementOf(node.target);
}

/// The one element that [node] spreads from a literal, or `null`.
Expression? _elementSpreadBy(SpreadElement node) =>
    node.isNullAware ? null : _onlyElementOf(node.expression);

/// The one element of [expression] where it is a list or set literal of
/// one plain element without type arguments.
Expression? _onlyElementOf(Expression? expression) {
  final literal = expression?.unParenthesized;
  final elements = switch (literal) {
    ListLiteral(typeArguments: null, :final elements) => elements,
    SetOrMapLiteral(typeArguments: null, :final elements, isSet: true) =>
      elements,
    _ => null,
  };
  if (elements case [final Expression only]) return only;
  return null;
}

/// The node of the violation at [site] with the element that takes its
/// place, or `null` where there is none to fix.
(AstNode, Expression)? _readingAt(FixSite site) {
  final node = site.unit.unit.nodeCovering(
    offset: site.offset,
    length: site.length,
  );
  final element = switch (node) {
    final PropertyAccess access => _elementReadBy(access),
    final SpreadElement spread => _elementSpreadBy(spread),
    _ => null,
  };
  if (node == null ||
      element == null ||
      node.offset != site.offset ||
      node.length != site.length ||
      _hasComment(node, element)) {
    return null;
  }
  return (node, element);
}

/// Whether a comment stands in [node] before or after [element], where
/// writing the element alone would lose it.
bool _hasComment(AstNode node, Expression element) {
  final afterElement = element.endToken.next;
  return hasCommentBetween(
        node.beginToken.next ?? element.beginToken,
        element.beginToken,
      ) ||
      (afterElement != null &&
          afterElement.offset < node.end &&
          hasCommentBetween(afterElement, node.endToken));
}

bool _hasElement(FixSite site) => _readingAt(site) != null;

void _writeElement(FixSite site, DartFileEditBuilder builder) {
  final reading = _readingAt(site);
  if (reading == null) return;
  final (node, element) = reading;
  final text = site.unit.content.substring(element.offset, element.end);
  builder.addSimpleReplacement(
    SourceRange(node.offset, node.length),
    node is Expression ? substitutedText(node, text, element.precedence) : text,
  );
}
