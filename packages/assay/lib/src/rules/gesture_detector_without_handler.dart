import 'package:analysis_server_plugin/edit/change_builder/change_builder.dart';
import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/visitor.dart';
import 'package:analyzer/source/source_range.dart';
import 'package:assay/src/rule_core/resolved_unit.dart';
import 'package:assay/src/rule_core/rule.dart';
import 'package:assay/src/rule_core/rule_fix.dart';
import 'package:assay/src/rule_core/rule_parameters.dart';
import 'package:assay/src/rule_core/tier.dart';
import 'package:assay/src/rule_core/violation.dart';
import 'package:assay/src/rules/flutter_types.dart';
import 'package:assay/src/rules/widget_arguments.dart';
import 'package:assay/src/rules/widget_expressions.dart';

/// Reports each `GestureDetector` of Flutter that is given no handler: it
/// detects gestures for nobody, and only adds a widget to the tree.
///
/// A handler is an argument whose name starts with `on`, such as `onTap`,
/// and whose value is not the literal `null`. A widget of a class that
/// extends `GestureDetector` is not looked at.
///
/// Each violation covers the name of the constructor. Its fix puts the
/// `child` of the detector in its place, and is not offered for a detector
/// that has no child.
final class GestureDetectorWithoutHandler extends Rule {
  /// Creates the rule.
  const GestureDetectorWithoutHandler();

  @override
  String get name => 'gesture_detector_without_handler';

  @override
  Tier get tier => Tier.advisory;

  @override
  RuleScope get scope => RuleScope.flutter;

  @override
  String get message =>
      'This GestureDetector has no handler, so it detects nothing and only '
      'adds a widget to the tree.';

  @override
  String get howToFix =>
      'Give it the handler it is meant for, or put its child in its place.';

  @override
  RuleFix get fix => const RuleFix(
    description: 'Replace the GestureDetector with its child',
    write: _replaceWithChild,
    isAvailableAt: _hasChild,
  );

  @override
  List<Violation> violationsIn(ResolvedUnit unit, RuleParameters parameters) {
    final idle = <ConstructorName>[];
    unit.unit.accept(_DetectorVisitor(idle));
    return [for (final name in idle) violationAt(unit, name)];
  }
}

/// Whether [node] creates a `GestureDetector` of Flutter without a handler.
bool _isIdleDetector(InstanceCreationExpression node) {
  final widget = widgetClassCreatedBy(node);
  return widget != null &&
      isFlutterClass(widget, 'GestureDetector') &&
      !givenArgumentNames(node.argumentList).any(_isHandler);
}

bool _isHandler(String argument) =>
    argument.length > 2 &&
    argument.startsWith('on') &&
    argument[2].toUpperCase() == argument[2];

/// Collects, in source order, the constructor names of the gesture
/// detectors without a handler.
final class _DetectorVisitor extends RecursiveAstVisitor<void> {
  _DetectorVisitor(this._idle);

  final List<ConstructorName> _idle;

  @override
  void visitInstanceCreationExpression(InstanceCreationExpression node) {
    if (_isIdleDetector(node)) _idle.add(node.constructorName);
    super.visitInstanceCreationExpression(node);
  }
}

/// The detector that the violation at [site] covers the constructor name
/// of, with its child; `null` where it has no child.
({InstanceCreationExpression detector, Expression child})? _detectorAt(
  FixSite site,
) {
  final node = site.unit.unit.nodeCovering(
    offset: site.offset,
    length: site.length,
  );
  final name = node?.thisOrAncestorOfType<ConstructorName>();
  final detector = name?.parent;
  if (name == null ||
      name.offset != site.offset ||
      name.length != site.length ||
      detector is! InstanceCreationExpression ||
      !_isIdleDetector(detector)) {
    return null;
  }
  final child = namedArgumentOf(detector.argumentList, 'child');
  final value = child?.argumentExpression;
  return value == null || value.unParenthesized is NullLiteral
      ? null
      : (detector: detector, child: value);
}

bool _hasChild(FixSite site) => _detectorAt(site) != null;

void _replaceWithChild(FixSite site, DartFileEditBuilder builder) {
  final found = _detectorAt(site);
  if (found == null) return;
  final child = found.child;
  builder.addSimpleReplacement(
    SourceRange(found.detector.offset, found.detector.length),
    site.unit.content.substring(child.offset, child.end),
  );
}
