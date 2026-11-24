import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/visitor.dart';
import 'package:analyzer/dart/element/element.dart';
import 'package:assay/src/rule_core/resolved_unit.dart';
import 'package:assay/src/rule_core/rule.dart';
import 'package:assay/src/rule_core/rule_parameters.dart';
import 'package:assay/src/rule_core/tier.dart';
import 'package:assay/src/rule_core/violation.dart';
import 'package:assay/src/rules/value_text.dart';

/// Reports an object created where it is thrown whose class has no
/// `toString` of its own: `throw PaymentFailed(code)`.
///
/// What reports an uncaught error, a log of a caught one and a failing
/// test show the error by its `toString`, so all they show of it is
/// "Instance of 'PaymentFailed'", without the code or the message the
/// object holds. Implementing `Exception` or extending `Error` gives no
/// text either.
///
/// Only an object created in the `throw` itself is reported, whose class
/// is then known: neither abstract nor sealed, created by a constructor
/// that is not a factory, and with no `toString` declared by it or a class
/// or a mixin above it. A violation covers the creation.
final class ThrownObjectWithoutToString extends Rule {
  /// Creates the rule.
  const ThrownObjectWithoutToString();

  @override
  String get name => 'thrown_object_without_to_string';

  @override
  Tier get tier => Tier.advisory;

  @override
  RuleScope get scope => RuleScope.dart;

  @override
  String get message =>
      "The thrown object's class declares no toString, so every report of "
      "the error reads \"Instance of 'Name'\" and loses what it holds.";

  @override
  String get howToFix =>
      'Declare a toString in the class that names the error and the values '
      'it holds.';

  @override
  List<Violation> violationsIn(ResolvedUnit unit, RuleParameters parameters) {
    final thrown = <InstanceCreationExpression>[];
    unit.unit.accept(_TextlessThrows(thrown, unit.libraryElement));
    return [for (final creation in thrown) violationAt(unit, creation)];
  }
}

/// Collects each object created in a `throw` whose class has the default
/// text.
final class _TextlessThrows extends RecursiveAstVisitor<void> {
  _TextlessThrows(this._thrown, this._library);

  final List<InstanceCreationExpression> _thrown;
  final LibraryElement _library;

  @override
  void visitThrowExpression(ThrowExpression node) {
    final thrown = node.expression.unParenthesized;
    if (thrown is InstanceCreationExpression &&
        !(thrown.constructorName.element?.isFactory ?? true) &&
        showsDefaultText(thrown.staticType, _library)) {
      _thrown.add(thrown);
    }
    super.visitThrowExpression(node);
  }
}
