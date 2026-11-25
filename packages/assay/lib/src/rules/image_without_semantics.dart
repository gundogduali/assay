import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/visitor.dart';
import 'package:analyzer/dart/element/type.dart';
import 'package:assay/src/configuration/configuration.dart' show Preset;
import 'package:assay/src/rule_core/resolved_unit.dart';
import 'package:assay/src/rule_core/rule.dart';
import 'package:assay/src/rule_core/rule_parameters.dart';
import 'package:assay/src/rule_core/tier.dart';
import 'package:assay/src/rule_core/violation.dart';
import 'package:assay/src/rules/flutter_types.dart';
import 'package:assay/src/rules/widget_arguments.dart';

/// Reports an `Image` of Flutter, made by any of its constructors, that
/// says neither what it shows nor that it shows nothing to be read out: it
/// is given no `semanticLabel` and no `excludeFromSemantics`. A screen
/// reader then announces an image and nothing of what it shows.
///
/// A decorative image says so with `excludeFromSemantics: true`, and is
/// not reported. Neither is an image that a widget of Flutter built around
/// it, in the same code, describes or hides: a `Semantics`, an
/// `ExcludeSemantics`, a `MergeSemantics`, a `BlockSemantics` or a
/// `Tooltip`. A `semanticLabel` or an `excludeFromSemantics` given any
/// value, as a wrapper widget passes on its own, counts as given.
///
/// A violation covers the constructor of the image.
final class ImageWithoutSemantics extends Rule {
  /// Creates the rule.
  const ImageWithoutSemantics();

  @override
  String get name => 'image_without_semantics';

  @override
  Tier get tier => Tier.advisory;

  @override
  RuleScope get scope => RuleScope.flutter;

  @override
  Preset get lowestPreset => Preset.strict;

  @override
  String get message =>
      'This image says neither what it shows nor that it is decoration, so '
      'a screen reader announces an image and nothing more.';

  @override
  String get howToFix =>
      "Give it a 'semanticLabel' that says what it shows, or "
      "'excludeFromSemantics: true' where it is decoration.";

  @override
  List<Violation> violationsIn(ResolvedUnit unit, RuleParameters parameters) {
    final images = <ConstructorName>[];
    unit.unit.accept(_SilentImages(images));
    return [for (final image in images) violationAt(unit, image)];
  }
}

/// The widgets of Flutter that describe or hide what they hold.
const _describing = {
  'Semantics',
  'ExcludeSemantics',
  'MergeSemantics',
  'BlockSemantics',
  'Tooltip',
};

/// The arguments of an image that say what it shows or that it is
/// decoration.
const _semanticArguments = {'semanticLabel', 'excludeFromSemantics'};

/// Collects the constructor name of each image that says nothing to a
/// screen reader.
final class _SilentImages extends RecursiveAstVisitor<void> {
  _SilentImages(this._images);

  final List<ConstructorName> _images;

  @override
  void visitInstanceCreationExpression(InstanceCreationExpression node) {
    if (_isImage(node) &&
        !_semanticArguments.any(
          (name) => namedArgumentOf(node.argumentList, name) != null,
        ) &&
        !_isDescribedAround(node)) {
      _images.add(node.constructorName);
    }
    super.visitInstanceCreationExpression(node);
  }
}

bool _isImage(InstanceCreationExpression node) {
  final type = node.staticType;
  return type is InterfaceType && isFlutterClass(type.element, 'Image');
}

/// Whether a widget of Flutter that describes or hides what it holds is
/// built around [image], in the same code.
bool _isDescribedAround(InstanceCreationExpression image) {
  for (var node = image.parent; node != null; node = node.parent) {
    final type = node is InstanceCreationExpression ? node.staticType : null;
    if (type is InterfaceType &&
        _describing.any(
          (name) => isOrExtendsFlutterClass(type.element, name),
        )) {
      return true;
    }
  }
  return false;
}
