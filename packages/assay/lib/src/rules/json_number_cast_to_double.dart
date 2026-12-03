import 'package:analysis_server_plugin/edit/change_builder/change_builder.dart';
import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/visitor.dart';
import 'package:analyzer/dart/element/nullability_suffix.dart';
import 'package:analyzer/source/source_range.dart';
import 'package:assay/src/configuration/configuration.dart' show Preset;
import 'package:assay/src/rule_core/resolved_unit.dart';
import 'package:assay/src/rule_core/rule.dart';
import 'package:assay/src/rule_core/rule_fix.dart';
import 'package:assay/src/rule_core/rule_parameters.dart';
import 'package:assay/src/rule_core/tier.dart';
import 'package:assay/src/rule_core/violation.dart';
import 'package:assay/src/rules/decoded_json.dart';
import 'package:assay/src/rules/known_conditions.dart';
import 'package:assay/src/rules/same_code.dart';

/// Reports each cast of decoded JSON to `double` or `double?`:
/// `json['price'] as double` throws on the Dart VM where the JSON holds a
/// number without a fraction, `41`, which decoding makes an `int`.
///
/// A value is decoded JSON where the rule can see that it is, by
/// [DecodedJson], as for the rule `json_cast_to_typed_collection`: the
/// result of `jsonDecode` or of a function or a method named in
/// [decoders], an index into decoded JSON, a local variable that one of
/// these initializes, or the parameter of a `fromJson`. A cast of any
/// other value, and a cast of decoded JSON to `num`, `int` or `Object`, is
/// left alone, and so is a cast whose value the code has tested to be a
/// `double` before: where `value is double` is known true, or
/// `value is! double` known false, for the same code `value`, in the
/// then-part of an `if` or a conditional, on the right of `&&`, or after
/// `if (value is! double) return 0;`.
///
/// A violation covers the cast. Its fix casts to `num` and converts:
/// `x as double` becomes `(x as num).toDouble()`, and `x as double?`
/// becomes `(x as num?)?.toDouble()`.
final class JsonNumberCastToDouble extends Rule {
  /// Creates the rule.
  const JsonNumberCastToDouble();

  /// The rule parameter that names further functions and methods whose
  /// result is decoded JSON, the one of `json_cast_to_typed_collection`.
  static const StringListRuleParameter decoders = jsonDecoders;

  @override
  String get name => 'json_number_cast_to_double';

  @override
  Tier get tier => Tier.blocking;

  @override
  RuleScope get scope => RuleScope.dart;

  @override
  Preset get lowestPreset => Preset.recommended;

  @override
  String get message =>
      'Decoding makes a JSON number without a fraction an int, so this cast '
      'of decoded JSON to double throws where the value is a whole number.';

  @override
  String get howToFix =>
      "Cast to 'num' and convert: '(value as num).toDouble()'.";

  @override
  RuleParameterSchema get parameterSchema =>
      const RuleParameterSchema([decoders]);

  @override
  RuleFix get fix => const RuleFix(
    description: "Cast to 'num' and call 'toDouble'",
    write: _convert,
    isAvailableAt: _isConvertible,
  );

  @override
  List<Violation> violationsIn(ResolvedUnit unit, RuleParameters parameters) {
    final origins = DecodedJson.of(unit.unit, parameters.valueOf(decoders));
    final casts = <AsExpression>[];
    unit.unit.accept(_DoubleCasts(casts, origins));
    return [for (final cast in casts) violationAt(unit, cast)];
  }
}

/// Collects each cast of decoded JSON to `double` or `double?`.
final class _DoubleCasts extends RecursiveAstVisitor<void> {
  _DoubleCasts(this._casts, this._origins);

  final List<AsExpression> _casts;
  final DecodedJson _origins;

  @override
  void visitAsExpression(AsExpression node) {
    if ((node.type.type?.isDartCoreDouble ?? false) &&
        _origins.isDecoded(node.expression) &&
        !_isTestedDouble(node)) {
      _casts.add(node);
    }
    super.visitAsExpression(node);
  }
}

/// Whether the value that [cast] casts is known to be a `double` where the
/// cast runs: a test of the same code with `is double` is known true, or
/// one with `is! double` known false.
bool _isTestedDouble(AsExpression cast) => isKnownAt(
  cast,
  (condition, {required isTrue}) =>
      condition is IsExpression &&
      (condition.type.type?.isDartCoreDouble ?? false) &&
      (condition.notOperator == null) == isTrue &&
      sameCode(
        condition.expression.unParenthesized,
        cast.expression.unParenthesized,
      ),
);

/// The cast that the violation at [site] covers, where its type is written
/// as `double` or `double?` without a prefix.
AsExpression? _castAt(FixSite site) {
  final node = site.unit.unit.nodeCovering(
    offset: site.offset,
    length: site.length,
  );
  if (node is! AsExpression ||
      node.offset != site.offset ||
      node.length != site.length) {
    return null;
  }
  return switch (node.type) {
    NamedType(:final importPrefix, :final name, :final typeArguments)
        when importPrefix == null &&
            name.lexeme == 'double' &&
            typeArguments == null =>
      node,
    _ => null,
  };
}

bool _isConvertible(FixSite site) => _castAt(site) != null;

void _convert(FixSite site, DartFileEditBuilder builder) {
  final cast = _castAt(site);
  if (cast == null) return;
  final nullable =
      cast.type.type?.nullabilitySuffix == NullabilitySuffix.question;
  final operand = site.unit.content.substring(
    cast.expression.offset,
    cast.expression.end,
  );
  final replaced = _replacedBy(cast, nullable: nullable);
  builder.addSimpleReplacement(
    SourceRange(replaced.offset, replaced.length),
    nullable
        ? '($operand as num?)?.toDouble()'
        : '($operand as num).toDouble()',
  );
}

/// What the conversion takes the place of: the parentheses around [cast]
/// where they hold nothing else and the conversion needs none, and [cast]
/// itself otherwise. A [nullable] conversion keeps the parentheses that end
/// its chain of null-aware accesses before a selector or a `!`.
Expression _replacedBy(AsExpression cast, {required bool nullable}) {
  final parent = cast.parent;
  if (parent is! ParenthesizedExpression) return cast;
  if (nullable && _isSelected(parent)) return cast;
  return parent;
}

/// Whether [node] is the target of a member access, an index, a call or a
/// cascade, or the operand of a `!`.
bool _isSelected(ParenthesizedExpression node) => switch (node.parent) {
  MethodInvocation(:final target) ||
  PropertyAccess(:final target) ||
  IndexExpression(:final target) => target == node,
  CascadeExpression(:final target) => target == node,
  FunctionExpressionInvocation(:final function) => function == node,
  PostfixExpression(:final operand) => operand == node,
  _ => false,
};
