import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/visitor.dart';
import 'package:analyzer/dart/element/nullability_suffix.dart';
import 'package:analyzer/dart/element/type.dart';
import 'package:assay/src/configuration/configuration.dart';
import 'package:assay/src/rule_core/resolved_unit.dart';
import 'package:assay/src/rule_core/rule.dart';
import 'package:assay/src/rule_core/rule_parameters.dart';
import 'package:assay/src/rule_core/tier.dart';
import 'package:assay/src/rule_core/violation.dart';
import 'package:assay/src/rules/decoded_json.dart';

/// Reports each cast of decoded JSON to a list, an iterable or a map of a
/// narrower element type than decoding gives:
/// `jsonDecode(text) as List<String>` and `json['tags'] as List<String>`
/// always throw where the value is a list, since decoding makes every list
/// a `List<dynamic>` and every map a `Map<String, dynamic>`, whatever their
/// elements are.
///
/// A value is decoded JSON where the rule can see that it is, by
/// [DecodedJson]: the result of `jsonDecode` or of a function or a method
/// named in [decoders], an index into decoded JSON, a local variable that
/// one of these initializes, or the parameter of a `fromJson`.
///
/// A map or a list from anywhere else, which may well be built by hand with
/// typed elements, is left alone, and so is a cast to `List<dynamic>`,
/// `List<Object?>`, `Map<String, dynamic>` or `Map<String, Object?>`, which
/// holds. A violation covers the cast.
final class JsonCastToTypedCollection extends Rule {
  /// Creates the rule.
  const JsonCastToTypedCollection();

  /// The rule parameter that names further functions and methods whose
  /// result is decoded JSON.
  static const StringListRuleParameter decoders = jsonDecoders;

  @override
  String get name => 'json_cast_to_typed_collection';

  @override
  Tier get tier => Tier.blocking;

  @override
  RuleScope get scope => RuleScope.dart;

  @override
  Preset get lowestPreset => Preset.recommended;

  @override
  String get message =>
      'Decoded JSON holds lists of dynamic and maps of String to dynamic, so '
      'this cast to a collection of a narrower type throws.';

  @override
  String get howToFix =>
      "Cast to 'List<dynamic>' or 'Map<String, dynamic>' and convert the "
      "elements, for example with 'List<String>.from' or a 'map' that casts "
      'each one.';

  @override
  RuleParameterSchema get parameterSchema =>
      const RuleParameterSchema([decoders]);

  @override
  List<Violation> violationsIn(ResolvedUnit unit, RuleParameters parameters) {
    final origins = DecodedJson.of(unit.unit, parameters.valueOf(decoders));
    final casts = <AsExpression>[];
    unit.unit.accept(_JsonCastCollector(casts, origins));
    return [for (final cast in casts) violationAt(unit, cast)];
  }
}

/// Collects each cast of decoded JSON to a collection of a narrower type.
final class _JsonCastCollector extends RecursiveAstVisitor<void> {
  _JsonCastCollector(this._casts, this._origins);

  final List<AsExpression> _casts;
  final DecodedJson _origins;

  @override
  void visitAsExpression(AsExpression node) {
    if (_isNarrowCollection(node.type.type) &&
        _origins.isDecoded(node.expression)) {
      _casts.add(node);
    }
    super.visitAsExpression(node);
  }
}

/// Whether [type] is a list, an iterable or a map that decoded JSON is not.
bool _isNarrowCollection(DartType? type) {
  if (type is! InterfaceType) return false;
  final arguments = type.typeArguments;
  if (type.isDartCoreList || type.isDartCoreIterable) {
    return !_isTop(arguments.single);
  }
  if (type.isDartCoreMap) {
    final key = arguments.first;
    return !(key.isDartCoreString || _isTop(key)) || !_isTop(arguments.last);
  }
  return false;
}

/// Whether [type] is `dynamic` or `Object?`, which every element of decoded
/// JSON has.
bool _isTop(DartType type) =>
    type is DynamicType ||
    (type.isDartCoreObject &&
        type.nullabilitySuffix == NullabilitySuffix.question);
