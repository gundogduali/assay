import 'package:analysis_server_plugin/edit/change_builder/change_builder.dart';
import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/visitor.dart';
import 'package:analyzer/dart/element/element.dart';
import 'package:analyzer/dart/element/nullability_suffix.dart';
import 'package:analyzer/dart/element/type.dart';
import 'package:analyzer/source/source_range.dart';
import 'package:assay/src/rule_core/resolved_unit.dart';
import 'package:assay/src/rule_core/rule.dart';
import 'package:assay/src/rule_core/rule_fix.dart';
import 'package:assay/src/rule_core/rule_parameters.dart';
import 'package:assay/src/rule_core/tier.dart';
import 'package:assay/src/rule_core/violation.dart';

/// Reports each cast to an extension type, `value as Meters`.
///
/// An extension type exists only while the code is compiled; at run time a
/// value of it is a value of its representation type. A cast to it
/// therefore checks the representation type alone: `-3 as Meters` passes,
/// and so does any `int`, whatever the extension type promises of its
/// values. The cast reads as a check that never happens.
///
/// A cast from an extension type to another type is not reported, and
/// neither is a cast of a value that already has the extension type, which
/// is the analyzer's unnecessary cast.
///
/// A violation covers the cast. Its fix writes a call of the extension
/// type's representation constructor, `Meters(value)`, which does what the
/// cast did and says so. It is offered where that compiles: the cast is to
/// a type that is not nullable, the value already has the representation
/// type, and the constructor is one the code can call.
final class CastToExtensionType extends Rule {
  /// Creates the rule.
  const CastToExtensionType();

  @override
  String get name => 'cast_to_extension_type';

  @override
  Tier get tier => Tier.advisory;

  @override
  RuleScope get scope => RuleScope.dart;

  @override
  String get message =>
      'A cast to an extension type checks only its representation type, so '
      'it passes for every such value and checks nothing that the extension '
      'type adds.';

  @override
  String get howToFix =>
      'Create the value with a constructor of the extension type, or cast to '
      'the representation type and wrap the result.';

  @override
  RuleFix get fix => const RuleFix(
    description: "Call the extension type's constructor",
    write: _wrap,
    isAvailableAt: _isWrappable,
  );

  @override
  List<Violation> violationsIn(ResolvedUnit unit, RuleParameters parameters) {
    final casts = <AsExpression>[];
    unit.unit.accept(_ExtensionCastCollector(casts, unit));
    return [for (final cast in casts) violationAt(unit, cast)];
  }
}

/// Collects each cast to an extension type of a value that does not have
/// it yet.
final class _ExtensionCastCollector extends RecursiveAstVisitor<void> {
  _ExtensionCastCollector(this._casts, this._unit);

  final List<AsExpression> _casts;
  final ResolvedUnit _unit;

  @override
  void visitAsExpression(AsExpression node) {
    final target = node.type.type;
    final value = node.expression.staticType;
    if (target is InterfaceType &&
        target.element is ExtensionTypeElement &&
        value != null &&
        !_unit.typeSystem.isSubtypeOf(value, target)) {
      _casts.add(node);
    }
    super.visitAsExpression(node);
  }
}

/// The cast that the violation at [site] covers.
AsExpression? _castAt(FixSite site) {
  final node = site.unit.unit.nodeCovering(
    offset: site.offset,
    length: site.length,
  );
  return node is AsExpression ? node : null;
}

/// The call of the representation constructor that does what the cast at
/// [site] does, or `null` where it would not compile.
String? _callFor(FixSite site) {
  final cast = _castAt(site);
  final target = cast?.type.type;
  if (cast == null ||
      target is! InterfaceType ||
      target.nullabilitySuffix != NullabilitySuffix.none) {
    return null;
  }
  final element = target.element;
  if (element is! ExtensionTypeElement) return null;
  final constructor = _callableName(element, site.unit.libraryElement);
  final value = cast.expression.staticType;
  final representation = element.representation.type;
  if (constructor == null ||
      value == null ||
      representation.element is ExtensionTypeElement ||
      !site.unit.typeSystem.isSubtypeOf(value, target.extensionTypeErasure)) {
    return null;
  }
  final text = site.unit.content;
  final type = text.substring(cast.type.offset, cast.type.end);
  final operand = text.substring(cast.expression.offset, cast.expression.end);
  return '$type$constructor($operand)';
}

/// How the representation constructor of [element] is named in a call from
/// [library]: an empty string for the unnamed one, `.name` for a named one,
/// and `null` for a private one of another library.
String? _callableName(ExtensionTypeElement element, LibraryElement library) {
  final constructor = element.primaryConstructor;
  final name = constructor.name;
  if (name == null || name.isEmpty || name == 'new') return '';
  if (name.startsWith('_') && constructor.library != library) return null;
  return '.$name';
}

bool _isWrappable(FixSite site) => _callFor(site) != null;

void _wrap(FixSite site, DartFileEditBuilder builder) {
  final cast = _castAt(site);
  final call = _callFor(site);
  if (cast == null || call == null) return;
  builder.addSimpleReplacement(SourceRange(cast.offset, cast.length), call);
}
