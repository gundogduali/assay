import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/visitor.dart';
import 'package:assay/src/configuration/configuration.dart';
import 'package:assay/src/rule_core/resolved_unit.dart';
import 'package:assay/src/rule_core/rule.dart';
import 'package:assay/src/rule_core/rule_parameters.dart';
import 'package:assay/src/rule_core/tier.dart';
import 'package:assay/src/rule_core/violation.dart';

/// Reports a written type of a future of a future: `Future<Future<int>>`,
/// or a `FutureOr` of a `Future`. One `await` of such a value gives the
/// inner future and not its value, and a caller that awaits once believes
/// the work is done when it has only started.
///
/// Only a type written in the code is looked at, in any place a type is
/// written; an inferred one is not. A type nested deeper is reported once,
/// at the outermost future. A violation covers the written type.
final class NestedFuture extends Rule {
  /// Creates the rule.
  const NestedFuture();

  @override
  String get name => 'nested_future';

  @override
  Tier get tier => Tier.advisory;

  @override
  RuleScope get scope => RuleScope.dart;

  @override
  Preset get lowestPreset => Preset.strict;

  @override
  String get message =>
      'A future of a future needs two awaits for its value, and one await '
      'gives only the inner future.';

  @override
  String get howToFix =>
      'Flatten it to one Future, awaiting the inner future where it is '
      'made.';

  @override
  List<Violation> violationsIn(ResolvedUnit unit, RuleParameters parameters) {
    final types = <NamedType>[];
    unit.unit.accept(_NestedFutures(types));
    return [for (final type in types) violationAt(unit, type)];
  }
}

/// Collects each outermost written future of a future.
final class _NestedFutures extends RecursiveAstVisitor<void> {
  _NestedFutures(this._types);

  final List<NamedType> _types;

  @override
  void visitNamedType(NamedType node) {
    final type = node.type;
    final inner = node.typeArguments?.arguments.firstOrNull?.type;
    if (type != null &&
        (type.isDartAsyncFuture || type.isDartAsyncFutureOr) &&
        inner != null &&
        inner.isDartAsyncFuture) {
      _types.add(node);
      return;
    }
    super.visitNamedType(node);
  }
}
