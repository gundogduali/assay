import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/visitor.dart';
import 'package:assay/src/configuration/configuration.dart';
import 'package:assay/src/rule_core/resolved_unit.dart';
import 'package:assay/src/rule_core/rule.dart';
import 'package:assay/src/rule_core/rule_parameters.dart';
import 'package:assay/src/rule_core/tier.dart';
import 'package:assay/src/rule_core/violation.dart';
import 'package:assay/src/rules/repeatable.dart';
import 'package:assay/src/rules/same_code.dart';

/// Reports each key of a map literal that repeats an earlier key of the
/// same literal, so that the value of the earlier entry is replaced before
/// anyone can read it: `{id: first, id: second}`.
///
/// Two keys are the same when they are the same code, as `no_equal_branches`
/// compares branches, and that code is repeatable: a local variable, a
/// parameter, `this`, a `final` field or a chain of them. A getter written in
/// the source, an index operator and a call can give another key each time,
/// and are never taken for the same key.
///
/// A key that is a constant is left to the analyzer, which reports two
/// equal constant keys as `equal_keys_in_map` in any map literal. Only the
/// entries of the literal itself are compared: an entry under an `if` or a
/// `for`, or one that a spread brings, may not be there at all.
///
/// A violation covers the key that repeats, and each further repetition is
/// a violation of its own.
final class DuplicateMapKey extends Rule {
  /// Creates the rule.
  const DuplicateMapKey();

  @override
  String get name => 'duplicate_map_key';

  @override
  Tier get tier => Tier.blocking;

  @override
  RuleScope get scope => RuleScope.dart;

  @override
  Preset get lowestPreset => Preset.recommended;

  @override
  String get message =>
      'This key repeats an earlier key of the same map literal, so the value '
      'of the earlier entry is lost.';

  @override
  String get howToFix =>
      'Write the key that was meant, or delete the entry whose value is not '
      'wanted.';

  @override
  List<Violation> violationsIn(ResolvedUnit unit, RuleParameters parameters) {
    final keys = <Expression>[];
    unit.unit.accept(_RepeatedKeyCollector(keys));
    return [for (final key in keys) violationAt(unit, key)];
  }
}

/// Collects each key of a map literal that repeats an earlier one.
final class _RepeatedKeyCollector extends RecursiveAstVisitor<void> {
  _RepeatedKeyCollector(this._keys);

  final List<Expression> _keys;

  @override
  void visitSetOrMapLiteral(SetOrMapLiteral node) {
    final keys = [
      for (final element in node.elements)
        if (element is MapLiteralEntry && _isComparable(element.key))
          element.key,
    ];
    for (var later = 1; later < keys.length; later++) {
      final key = keys[later];
      if (keys.take(later).any((earlier) => sameCode(earlier, key))) {
        _keys.add(key);
      }
    }
    super.visitSetOrMapLiteral(node);
  }

  /// Whether [key] is compared with the other keys: it is repeatable, and
  /// it is no constant, which the analyzer compares itself.
  static bool _isComparable(Expression key) =>
      key.computeConstantValue() == null && isRepeatable(key);
}
