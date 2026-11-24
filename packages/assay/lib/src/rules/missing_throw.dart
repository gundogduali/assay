import 'package:analysis_server_plugin/edit/change_builder/change_builder.dart';
import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/visitor.dart';
import 'package:analyzer/dart/element/element.dart';
import 'package:analyzer/dart/element/type.dart';
import 'package:assay/src/configuration/configuration.dart';
import 'package:assay/src/rule_core/resolved_unit.dart';
import 'package:assay/src/rule_core/rule.dart';
import 'package:assay/src/rule_core/rule_fix.dart';
import 'package:assay/src/rule_core/rule_parameters.dart';
import 'package:assay/src/rule_core/tier.dart';
import 'package:assay/src/rule_core/violation.dart';

/// Reports an error or an exception that is created as a statement of its
/// own and dropped: `ArgumentError.value(count);`. The `throw` was
/// forgotten, so nothing is thrown and the code goes on as if the check
/// had passed.
///
/// Only an object of a class that is the `Error` or the `Exception` of the
/// core library, or a subtype of one of them, counts, and only where its
/// creation is the whole statement. Any other object created and dropped,
/// a `Timer` or an object that registers itself, may be made for what its
/// constructor does, and is not reported.
///
/// A violation covers the creation. Its fix throws it.
final class MissingThrow extends Rule {
  /// Creates the rule.
  const MissingThrow();

  @override
  String get name => 'missing_throw';

  @override
  Tier get tier => Tier.blocking;

  @override
  RuleScope get scope => RuleScope.dart;

  @override
  Preset get lowestPreset => Preset.recommended;

  @override
  String get message =>
      'This error is created and dropped, so nothing is thrown and the code '
      'goes on as if nothing were wrong.';

  @override
  String get howToFix => "Throw it: write 'throw' before it.";

  @override
  RuleFix get fix => const RuleFix(
    description: 'Throw the created error',
    write: _throw,
    isAvailableAt: _isThrowable,
  );

  @override
  List<Violation> violationsIn(ResolvedUnit unit, RuleParameters parameters) {
    final dropped = <Expression>[];
    unit.unit.accept(_DroppedErrors(dropped));
    return [for (final creation in dropped) violationAt(unit, creation)];
  }
}

/// Collects each error or exception created as a statement of its own.
final class _DroppedErrors extends RecursiveAstVisitor<void> {
  _DroppedErrors(this._dropped);

  final List<Expression> _dropped;

  @override
  void visitExpressionStatement(ExpressionStatement node) {
    if (_droppedErrorOf(node) case final creation?) _dropped.add(creation);
    super.visitExpressionStatement(node);
  }
}

/// The creation that [statement] is, where it creates an error or an
/// exception and does nothing else.
InstanceCreationExpression? _droppedErrorOf(ExpressionStatement statement) =>
    switch (statement.expression) {
      final InstanceCreationExpression creation
          when _isErrorOrException(creation.staticType) =>
        creation,
      _ => null,
    };

/// Whether [type] is the `Error` or the `Exception` of the core library or
/// a subtype of one of them.
bool _isErrorOrException(DartType? type) {
  if (type is! InterfaceType) return false;
  return [
    type,
    ...type.allSupertypes,
  ].any((candidate) => _isCoreErrorClass(candidate.element));
}

bool _isCoreErrorClass(InterfaceElement element) =>
    element.library.isDartCore &&
    (element.name == 'Error' || element.name == 'Exception');

/// The creation that the violation at [site] covers.
InstanceCreationExpression? _creationAt(FixSite site) {
  final node = site.unit.unit.nodeCovering(
    offset: site.offset,
    length: site.length,
  );
  final statement = node?.thisOrAncestorOfType<ExpressionStatement>();
  if (statement == null) return null;
  final creation = _droppedErrorOf(statement);
  return creation != null &&
          creation.offset == site.offset &&
          creation.length == site.length
      ? creation
      : null;
}

bool _isThrowable(FixSite site) => _creationAt(site) != null;

void _throw(FixSite site, DartFileEditBuilder builder) {
  final creation = _creationAt(site);
  if (creation == null) return;
  builder.addSimpleInsertion(creation.offset, 'throw ');
}
