import 'package:analysis_server_plugin/edit/change_builder/change_builder.dart';
import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/token.dart';
import 'package:analyzer/dart/ast/visitor.dart';
import 'package:analyzer/dart/element/element.dart';
import 'package:analyzer/dart/element/type.dart';
import 'package:analyzer/source/source_range.dart';
import 'package:assay/src/configuration/configuration.dart' show Preset;
import 'package:assay/src/rule_core/resolved_unit.dart';
import 'package:assay/src/rule_core/rule.dart';
import 'package:assay/src/rule_core/rule_fix.dart';
import 'package:assay/src/rule_core/rule_parameters.dart';
import 'package:assay/src/rule_core/tier.dart';
import 'package:assay/src/rule_core/violation.dart';
import 'package:assay/src/rules/statement_unwrapping.dart';

/// Reports a search of the keys of a map for one key:
/// `prices.keys.contains(name)`, where `prices.containsKey(name)` asks
/// the map itself.
///
/// The two say the same: the contract of `Map.keys` is that its
/// `contains` answers through the `containsKey` of the map, and the maps
/// of the core libraries keep it. So the rule is about saying what is
/// meant, not about speed; a map of another library that broke the
/// contract would search its keys one by one, and be wrong besides.
///
/// Only `keys` of a value whose static type is a `Map` of `dart:core` or
/// implements it counts, read with `.` or `?.`, and only `contains` with
/// one argument; a cascade is not reported.
///
/// A violation covers the call from the map on. Its fix writes
/// `containsKey` in place of `keys.contains`, keeping a `?.` before
/// `keys`, where no comment stands between the two names.
final class ContainsOnMapKeys extends Rule {
  /// Creates the rule.
  const ContainsOnMapKeys();

  @override
  String get name => 'contains_on_map_keys';

  @override
  Tier get tier => Tier.advisory;

  @override
  RuleScope get scope => RuleScope.dart;

  @override
  Preset get lowestPreset => Preset.recommended;

  @override
  String get message =>
      'This searches the keys of a map for one key, which containsKey asks '
      'the map directly.';

  @override
  String get howToFix => "Call 'containsKey' on the map.";

  @override
  RuleFix get fix => const RuleFix(
    description: "Call 'containsKey'",
    write: _rewrite,
    isAvailableAt: _isRewritable,
  );

  @override
  List<Violation> violationsIn(ResolvedUnit unit, RuleParameters parameters) {
    final calls = <MethodInvocation>[];
    unit.unit.accept(_KeysSearches(calls));
    return [for (final call in calls) violationAt(unit, call)];
  }
}

/// Collects each `contains` of one argument on the keys of a map.
final class _KeysSearches extends RecursiveAstVisitor<void> {
  _KeysSearches(this._calls);

  final List<MethodInvocation> _calls;

  @override
  void visitMethodInvocation(MethodInvocation node) {
    if (_keysOperatorOf(node) != null) _calls.add(node);
    super.visitMethodInvocation(node);
  }
}

/// The operator before `keys` where [node] is `contains` of one argument
/// on the keys of a map, or `null` where it is anything else.
Token? _keysOperatorOf(MethodInvocation node) {
  final arguments = node.argumentList.arguments;
  if (node.methodName.name != 'contains' ||
      node.isCascaded ||
      arguments.length != 1 ||
      arguments.single is NamedArgument) {
    return null;
  }
  return switch (node.target) {
    PrefixedIdentifier(:final prefix, :final identifier, :final period)
        when _isMapKeys(prefix.staticType, identifier.element) =>
      period,
    PropertyAccess(:final target?, :final propertyName, :final operator)
        when !propertyName.inDeclarationContext() &&
            _isMapKeys(target.staticType, propertyName.element) =>
      operator,
    _ => null,
  };
}

/// Whether [getter], read on a value of static type [type], is the keys
/// of a map of `dart:core`.
bool _isMapKeys(DartType? type, Element? getter) {
  if (getter is! GetterElement || getter.name != 'keys') return false;
  if (type is! InterfaceType) return false;
  return type.isDartCoreMap ||
      type.allSupertypes.any((supertype) => supertype.isDartCoreMap);
}

/// The call of the violation at [site] with the operator before `keys`,
/// or `null` where it is no such call.
(MethodInvocation, Token)? _callAt(FixSite site) {
  final node = site.unit.unit.nodeCovering(
    offset: site.offset,
    length: site.length,
  );
  if (node is! MethodInvocation || node.offset != site.offset) return null;
  final operator = _keysOperatorOf(node);
  return operator == null || hasCommentBetween(operator, node.methodName.token)
      ? null
      : (node, operator);
}

bool _isRewritable(FixSite site) => _callAt(site) != null;

void _rewrite(FixSite site, DartFileEditBuilder builder) {
  if (_callAt(site) case (final call, final operator)) {
    builder.addSimpleReplacement(
      SourceRange(operator.offset, call.methodName.end - operator.offset),
      '${operator.lexeme}containsKey',
    );
  }
}
