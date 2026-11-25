import 'package:analysis_server_plugin/edit/change_builder/change_builder.dart';
import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/visitor.dart';
import 'package:analyzer/dart/element/type.dart';
import 'package:analyzer/dart/element/type_provider.dart';
import 'package:analyzer/dart/element/type_system.dart';
import 'package:analyzer/source/source_range.dart';
import 'package:assay/src/configuration/configuration.dart' show Preset;
import 'package:assay/src/rule_core/resolved_unit.dart';
import 'package:assay/src/rule_core/rule.dart';
import 'package:assay/src/rule_core/rule_fix.dart';
import 'package:assay/src/rule_core/rule_parameters.dart';
import 'package:assay/src/rule_core/tier.dart';
import 'package:assay/src/rule_core/violation.dart';
import 'package:assay/src/rules/list_item_deletion.dart';

/// Reports the type of a wildcard of a pattern that every value matched
/// there has: `case Object? _:`, `case dynamic _:`, and `case Shape _:`
/// or `Point(x: int _)` where the matched value is a `Shape` or the field
/// an `int`. The type tests nothing, and `_` alone matches the same.
///
/// A type is judged against the static type of the value it is matched
/// against: it tests nothing where that type is a subtype of it. A
/// matched value of type `dynamic` has every type, so there only `Object?`
/// and `dynamic` test nothing; `Object _` excludes null and is not
/// reported for a value that may be null.
///
/// Only a pattern of a case, of a switch or an if-case, is looked at. A
/// pattern that declares variables or assigns gives the value it matches
/// its type as context, which a wildcard's type can change.
///
/// A violation covers the type. Its fix deletes it with the space after
/// it, where no comment stands there.
final class WildcardTypeMatchesEverything extends Rule {
  /// Creates the rule.
  const WildcardTypeMatchesEverything();

  @override
  String get name => 'wildcard_type_matches_everything';

  @override
  Tier get tier => Tier.advisory;

  @override
  RuleScope get scope => RuleScope.dart;

  @override
  Preset get lowestPreset => Preset.recommended;

  @override
  String get message =>
      'Every value matched here has this type, so the wildcard tests '
      'nothing with it.';

  @override
  String get howToFix => 'Delete the type and keep the bare wildcard.';

  @override
  RuleFix get fix => const RuleFix(
    description: 'Delete the type',
    write: _delete,
    isAvailableAt: _isDeletable,
  );

  @override
  List<Violation> violationsIn(ResolvedUnit unit, RuleParameters parameters) {
    final types = <TypeAnnotation>[];
    unit.unit.accept(
      _EmptyWildcardTypes(types, unit.typeSystem, unit.typeProvider),
    );
    return [for (final type in types) violationAt(unit, type)];
  }
}

/// Collects the type of each wildcard of a case that tests nothing.
final class _EmptyWildcardTypes extends RecursiveAstVisitor<void> {
  _EmptyWildcardTypes(this._types, this._system, this._provider);

  final List<TypeAnnotation> _types;
  final TypeSystem _system;
  final TypeProvider _provider;

  @override
  void visitWildcardPattern(WildcardPattern node) {
    final type = node.type;
    if (type != null &&
        _standsInCase(node) &&
        _testsNothing(type.type, node.matchedValueType)) {
      _types.add(type);
    }
    super.visitWildcardPattern(node);
  }

  /// Whether [written], the type of a wildcard, holds every value of type
  /// [matched].
  bool _testsNothing(DartType? written, DartType? matched) {
    if (written == null || matched == null || matched is InvalidType) {
      return false;
    }
    if (_system.isSubtypeOf(_provider.objectQuestionType, written)) {
      return true;
    }
    return matched is! DynamicType && _system.isSubtypeOf(matched, written);
  }
}

/// Whether [pattern] is a part of the pattern of a case: of a switch
/// statement, a switch expression or an if-case.
bool _standsInCase(DartPattern pattern) {
  AstNode? node = pattern;
  while (node is DartPattern ||
      node is PatternField ||
      node is MapPatternEntry ||
      node is RestPatternElement) {
    node = node?.parent;
  }
  return node is GuardedPattern;
}

/// What a fix deletes at the violation at [site]: the type and the space
/// up to the name of the wildcard, or `null` where nothing can be deleted.
SourceRange? _deletionAt(FixSite site) {
  final node = site.unit.unit.nodeCovering(offset: site.offset);
  final wildcard = node?.thisOrAncestorOfType<WildcardPattern>();
  final type = wildcard?.type;
  if (wildcard == null || type == null || type.offset != site.offset) {
    return null;
  }
  final range = SourceRange(type.offset, wildcard.name.offset - type.offset);
  return hasCommentInside(range, type.beginToken) ? null : range;
}

bool _isDeletable(FixSite site) => _deletionAt(site) != null;

void _delete(FixSite site, DartFileEditBuilder builder) {
  if (_deletionAt(site) case final range?) builder.addDeletion(range);
}
