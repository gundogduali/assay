import 'package:analysis_server_plugin/edit/change_builder/change_builder.dart';
import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/visitor.dart';
import 'package:analyzer/dart/element/element.dart';
import 'package:assay/src/configuration/configuration.dart' show Preset;
import 'package:assay/src/rule_core/resolved_unit.dart';
import 'package:assay/src/rule_core/rule.dart';
import 'package:assay/src/rule_core/rule_fix.dart';
import 'package:assay/src/rule_core/rule_parameters.dart';
import 'package:assay/src/rule_core/tier.dart';
import 'package:assay/src/rule_core/violation.dart';
import 'package:assay/src/rules/flutter_types.dart';
import 'package:assay/src/rules/list_item_deletion.dart';
import 'package:assay/src/rules/widget_arguments.dart';
import 'package:assay/src/rules/widget_expressions.dart';

/// Reports a `Row`, `Column` or `Flex` of Flutter whose children are kept
/// apart by empty boxes of one size: `Column(children: [title,
/// SizedBox(height: 8), body, SizedBox(height: 8), footer])`, where
/// `Column(spacing: 8, children: [title, body, footer])` lays out the same.
///
/// The `spacing` of a flex puts that gap between each two children. The
/// boxes say it once per gap, and drift: a child added without its box,
/// or a gap changed in one place only.
///
/// Reported only where the two lay out the same, and only where the
/// constructor the call resolves to has a `spacing` parameter, which a
/// Flutter before that parameter does not have: Flutter's own `Row`,
/// `Column` and `Flex`, not a subclass; no `spacing` given; a
/// `mainAxisAlignment` of `start`, `center` or `end`, or none, since the
/// `space` alignments share out the free space among the children, boxes
/// included; a `Flex` with a `direction` written as a value of `Axis`;
/// and `children` written as a list of expressions, without `if`, `for`
/// or spreads, in which every second child is a gap box and no other is:
/// a box between each two children, none at the start or the end, none
/// beside another. A gap box is Flutter's own `SizedBox`, created with
/// its unnamed constructor and given only its size along the main axis
/// (`height` in a column, `width` in a row) as a constant; every gap box
/// of the list has the same size.
///
/// A violation covers the constructor name of the flex. Its fix deletes
/// the boxes and gives the flex their size as its `spacing`, written as
/// the first box writes it; it is not offered where a comment stands at a
/// box.
final class GapBoxesInsteadOfSpacing extends Rule {
  /// Creates the rule.
  const GapBoxesInsteadOfSpacing();

  @override
  String get name => 'gap_boxes_instead_of_spacing';

  @override
  Tier get tier => Tier.advisory;

  @override
  RuleScope get scope => RuleScope.flutter;

  @override
  Preset get lowestPreset => Preset.strict;

  @override
  String get message =>
      'Boxes of one size stand between these children only to keep them '
      'apart, which the spacing of the flex does.';

  @override
  String get howToFix =>
      "Delete the boxes and give their size to the flex as 'spacing'.";

  @override
  RuleFix get fix => const RuleFix(
    description: "Use 'spacing'",
    write: _rewrite,
    isAvailableAt: _isRewritable,
  );

  @override
  List<Violation> violationsIn(ResolvedUnit unit, RuleParameters parameters) {
    final flexes = <InstanceCreationExpression>[];
    unit.unit.accept(_SpacedFlexes(flexes));
    return [for (final flex in flexes) violationAt(unit, flex.constructorName)];
  }
}

/// Collects each flex whose gap boxes its spacing can take the place of.
final class _SpacedFlexes extends RecursiveAstVisitor<void> {
  _SpacedFlexes(this._flexes);

  final List<InstanceCreationExpression> _flexes;

  @override
  void visitInstanceCreationExpression(InstanceCreationExpression node) {
    if (_gapsOf(node) != null) _flexes.add(node);
    super.visitInstanceCreationExpression(node);
  }
}

/// The gap boxes of [node], a flex whose spacing can take their place, in
/// source order; `null` where [node] is any other creation.
List<InstanceCreationExpression>? _gapsOf(InstanceCreationExpression node) {
  final axis = _mainAxisSizeOf(node);
  final children = namedArgumentOf(node.argumentList, 'children');
  final list = children?.argumentExpression.unParenthesized;
  if (axis == null ||
      list is! ListLiteral ||
      namedArgumentOf(node.argumentList, 'spacing') != null ||
      !_alignsWithoutSharing(node) ||
      !_hasSpacing(node.constructorName.element)) {
    return null;
  }
  return _alternatingGaps(list.elements, axis);
}

/// The fewest children a list holds where a box stands between two others.
const _fewestWithOneGap = 3;

/// The gap boxes of [elements] where every second element is a gap box
/// along [axis] of one size and no other is, or `null`.
List<InstanceCreationExpression>? _alternatingGaps(
  List<CollectionElement> elements,
  String axis,
) {
  if (elements.length < _fewestWithOneGap || elements.length.isEven) {
    return null;
  }
  final gaps = <InstanceCreationExpression>[];
  for (var index = 0; index < elements.length; index++) {
    final element = elements[index];
    final isGap = _gapSize(element, axis) != null;
    if (isGap != index.isOdd) return null;
    if (element case final InstanceCreationExpression gap when isGap) {
      gaps.add(gap);
    }
  }
  final size = _gapSize(gaps.first, axis);
  return gaps.every((gap) => _gapSize(gap, axis) == size) ? gaps : null;
}

/// The name of the argument that sizes a box along the main axis of
/// [node]: `width` for a row, `height` for a column, and for a flex the
/// one its `direction` names; `null` where [node] is no flex of Flutter's
/// or its direction is not written as a value of `Axis`.
String? _mainAxisSizeOf(InstanceCreationExpression node) {
  final created = widgetClassCreatedBy(node);
  if (created == null) return null;
  if (isFlutterClass(created, 'Row')) return 'width';
  if (isFlutterClass(created, 'Column')) return 'height';
  if (!isFlutterClass(created, 'Flex')) return null;
  final direction = namedArgumentOf(node.argumentList, 'direction');
  return switch (_flutterEnumValue(direction?.argumentExpression, 'Axis')) {
    'horizontal' => 'width',
    'vertical' => 'height',
    _ => null,
  };
}

/// Whether the main axis alignment of [node] keeps the free space out of
/// the gaps: none is given, or `start`, `center` or `end`.
bool _alignsWithoutSharing(InstanceCreationExpression node) {
  final alignment = namedArgumentOf(node.argumentList, 'mainAxisAlignment');
  return alignment == null ||
      const {'start', 'center', 'end'}.contains(
        _flutterEnumValue(alignment.argumentExpression, 'MainAxisAlignment'),
      );
}

/// Whether [constructor] has a named parameter `spacing`.
bool _hasSpacing(ConstructorElement? constructor) =>
    constructor?.formalParameters.any(
      (parameter) => parameter.isNamed && parameter.name == 'spacing',
    ) ??
    false;

/// The name of the value of the Flutter enum named [enumName] that
/// [value] reads, or `null` where it reads none.
String? _flutterEnumValue(Expression? value, String enumName) {
  final element = switch (value?.unParenthesized) {
    PrefixedIdentifier(:final element) => element,
    PropertyAccess(:final propertyName) => propertyName.element,
    DotShorthandPropertyAccess(:final propertyName) => propertyName.element,
    _ => null,
  };
  if (element is! GetterElement) return null;
  final owner = element.enclosingElement;
  return owner is EnumElement && isFlutterClass(owner, enumName)
      ? element.name
      : null;
}

/// The size of [element] where it is a gap box along the main axis whose
/// size argument is named [axis], or `null` where it is anything else.
double? _gapSize(CollectionElement element, String axis) {
  if (element is! InstanceCreationExpression || !_isPlainSizedBox(element)) {
    return null;
  }
  final size = _sizeOf(element);
  if (size == null || size.name.lexeme != axis) return null;
  final result = size.argumentExpression.computeConstantValue();
  if (result == null || result.diagnostics.isNotEmpty) return null;
  final value = result.value;
  return value?.toDoubleValue() ?? value?.toIntValue()?.toDouble();
}

/// Whether [box] creates Flutter's own `SizedBox` with its unnamed
/// constructor.
bool _isPlainSizedBox(InstanceCreationExpression box) {
  final created = widgetClassCreatedBy(box);
  return box.constructorName.name == null &&
      created != null &&
      isFlutterClass(created, 'SizedBox');
}

/// The one argument of [box] where it is a named one, or `null`.
NamedArgument? _sizeOf(InstanceCreationExpression box) =>
    switch (box.argumentList.arguments) {
      [final NamedArgument size] => size,
      _ => null,
    };

/// The flex of the violation at [site] with its gap boxes, or `null` where
/// it is no such flex or a comment stands at one of its boxes.
(InstanceCreationExpression, List<InstanceCreationExpression>)? _flexAt(
  FixSite site,
) {
  final node = site.unit.unit
      .nodeCovering(offset: site.offset, length: site.length)
      ?.thisOrAncestorOfType<InstanceCreationExpression>();
  if (node == null || node.constructorName.offset != site.offset) return null;
  final gaps = _gapsOf(node);
  if (gaps == null) return null;
  for (final gap in gaps) {
    if (gap.beginToken.precedingComments != null ||
        hasCommentInside(rangeTakingOutItem(gap), gap.beginToken)) {
      return null;
    }
  }
  return (node, gaps);
}

bool _isRewritable(FixSite site) => _flexAt(site) != null;

void _rewrite(FixSite site, DartFileEditBuilder builder) {
  final found = _flexAt(site);
  if (found == null) return;
  final (flex, gaps) = found;
  final children = namedArgumentOf(flex.argumentList, 'children');
  final size = _sizeOf(gaps.first)?.argumentExpression;
  if (children != null && size != null) {
    final content = site.unit.content;
    final sizeText = content.substring(size.offset, size.end);
    final lineStart = content.lastIndexOf('\n', children.offset - 1) + 1;
    final before = content.substring(lineStart, children.offset);
    builder.addSimpleInsertion(
      children.offset,
      before.trim().isEmpty
          ? 'spacing: $sizeText,\n$before'
          : 'spacing: $sizeText, ',
    );
    for (final gap in gaps) {
      builder.addDeletion(rangeTakingOutItem(gap));
    }
  }
}
