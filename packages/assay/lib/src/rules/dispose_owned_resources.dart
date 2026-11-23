import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/visitor.dart';
import 'package:assay/src/rule_core/resolved_unit.dart';
import 'package:assay/src/rule_core/rule.dart';
import 'package:assay/src/rule_core/rule_fix.dart';
import 'package:assay/src/rule_core/rule_parameters.dart';
import 'package:assay/src/rule_core/tier.dart';
import 'package:assay/src/rule_core/violation.dart';
import 'package:assay/src/rules/dispose_owned_resources_fix.dart';
import 'package:assay/src/rules/owned_resources.dart';
import 'package:assay/src/rules/resource_types.dart';

/// Reports each resource that a Flutter `State` creates and never releases.
///
/// A resource is a field of a class that extends `State`, of a type that
/// has to be released: a subscription, a timer or a stream controller of
/// `dart:async`, a change notifier of Flutter (the text, scroll, page and
/// tab controllers, the focus node and the value notifier are such), its
/// animation controller or its ticker, and each type that
/// [extraDisposables] names. A type counts by itself and by its supertypes.
///
/// The State creates the resource when a constructor call, or the `listen`
/// call that gives a subscription, is assigned to the field anywhere in the
/// class. A field that only ever takes a value handed in from outside, such
/// as one of the widget, is not the State's to release.
///
/// The State releases the resource when its `dispose`, or a method of the
/// class that `dispose` calls, calls a method on the field that releases
/// it, or hands the field on: as an argument, in a collection, or to a
/// local variable. A method releases it when it is the release method of
/// the type, or when its name says release: `dispose`, `cancel` or `close`,
/// or a name with one of them as a word, whatever declares it. The same
/// call on the `sink` of the field counts as well.
///
/// Each violation covers the name of the field where it is declared.
///
/// Its fix adds the release calls to `dispose`, or adds a `dispose` that
/// makes them, where they can be decided, see [disposeOwnedResourcesFix].
final class DisposeOwnedResources extends Rule {
  /// Creates the rule.
  const DisposeOwnedResources();

  /// The rule parameter that names the resource types of the project's own,
  /// each with the method that releases it.
  static const extraDisposables = StringMapRuleParameter(
    name: 'extra_disposables',
    defaultValue: {},
    description:
        "Resource types of the project's own: for the name of each type, "
        'the name of the method that releases it.',
  );

  @override
  String get name => 'dispose_owned_resources';

  @override
  Tier get tier => Tier.blocking;

  @override
  RuleScope get scope => RuleScope.flutter;

  @override
  String get message =>
      'This State creates the resource and never releases it, so the '
      'resource keeps running, and keeps what it holds alive, after the '
      'State is gone.';

  @override
  String get howToFix =>
      "Release it in the 'dispose' of the State, before 'super.dispose()': "
      "call its 'dispose', 'cancel' or 'close'.";

  @override
  RuleFix get fix => disposeOwnedResourcesFix;

  @override
  RuleParameterSchema get parameterSchema =>
      const RuleParameterSchema([extraDisposables]);

  @override
  List<Violation> violationsIn(ResolvedUnit unit, RuleParameters parameters) {
    final unreleased = <VariableDeclaration>[];
    unit.unit.accept(
      _StateClassVisitor(
        unreleased,
        ResourceTypes(parameters.valueOf(extraDisposables)),
      ),
    );
    return [for (final field in unreleased) violationAt(unit, field.name)];
  }
}

/// Collects, from every class that extends Flutter's `State`, the fields
/// that are resources the class creates and never releases, in source order.
final class _StateClassVisitor extends RecursiveAstVisitor<void> {
  _StateClassVisitor(this._unreleased, this._types);

  final List<VariableDeclaration> _unreleased;
  final ResourceTypes _types;

  @override
  void visitClassDeclaration(ClassDeclaration node) {
    _unreleased.addAll([
      for (final resource in unreleasedResourcesOf(node, _types))
        resource.declaration,
    ]);
  }
}
