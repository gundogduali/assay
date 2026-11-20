import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/token.dart';
import 'package:analyzer/dart/ast/visitor.dart';
import 'package:analyzer/dart/element/nullability_suffix.dart';
import 'package:analyzer/dart/element/type.dart';
import 'package:assay/src/rule_core/resolved_unit.dart';
import 'package:assay/src/rule_core/rule.dart';
import 'package:assay/src/rule_core/rule_parameters.dart';
import 'package:assay/src/rule_core/tier.dart';
import 'package:assay/src/rule_core/violation.dart';

/// Reports each `dynamic` that is written as a type annotation or as a type
/// argument.
///
/// A type annotation is the type of something that is declared: a variable,
/// a field, a parameter, a return value, also inside a function type or a
/// record type. A type that is `dynamic` without the word being written is
/// not reported, and neither is the word where it is no type annotation and
/// no type argument: as the type of a cast or a type test, as the type a type
/// alias names, as a bound, as the type an extension is on, or as an
/// expression.
///
/// With [allowJsonMaps], the `dynamic` of a written `Map<String, dynamic>`
/// is not reported either: the second of the two type arguments `String` and
/// `dynamic`, written on a type, a map literal or a call that is a
/// `Map<String, dynamic>`. A `dynamic` type argument that makes such a map
/// without that pair being written is reported like any other.
///
/// Each violation covers the word `dynamic` itself.
final class AvoidDynamic extends Rule {
  /// Creates the rule.
  const AvoidDynamic();

  /// The rule parameter that allows `Map<String, dynamic>`.
  static const allowJsonMaps = BoolRuleParameter(
    name: 'allow_json_maps',
    defaultValue: true,
    description: 'Whether Map<String, dynamic> is allowed.',
  );

  @override
  String get name => 'avoid_dynamic';

  @override
  Tier get tier => Tier.blocking;

  @override
  RuleScope get scope => RuleScope.dart;

  @override
  String get message =>
      "'dynamic' switches off static type checking for this value.";

  @override
  String get howToFix =>
      "Write the real type; for a value of unknown type write 'Object?' and "
      'narrow it with a type test or a pattern.';

  @override
  RuleParameterSchema get parameterSchema =>
      const RuleParameterSchema([allowJsonMaps]);

  @override
  List<Violation> violationsIn(ResolvedUnit unit, RuleParameters parameters) {
    final words = <Token>[];
    unit.unit.accept(
      _DynamicCollector(
        words,
        allowJsonMaps: parameters.valueOf(allowJsonMaps),
      ),
    );
    return [for (final word in words) violationAt(unit, word)];
  }
}

/// Collects the word `dynamic` of every type annotation and type argument
/// that is written as `dynamic`, in source order.
final class _DynamicCollector extends RecursiveAstVisitor<void> {
  _DynamicCollector(this._words, {required this.allowJsonMaps});

  final List<Token> _words;

  /// Whether the `dynamic` of a written `Map<String, dynamic>` is left out.
  final bool allowJsonMaps;

  @override
  void visitNamedType(NamedType node) {
    if (_isWrittenDynamic(node) && _isReported(node)) _words.add(node.name);
    super.visitNamedType(node);
  }

  /// Whether [node] is the word `dynamic` naming the type `dynamic`. A type
  /// alias of `dynamic` is that type under another word.
  static bool _isWrittenDynamic(NamedType node) =>
      node.type is DynamicType && node.name.lexeme == _dynamicWord;

  bool _isReported(NamedType node) => switch (node.parent) {
    final TypeArgumentList arguments =>
      !(allowJsonMaps && _isValueOfJsonMap(node, arguments)),
    // The word is the type of a cast or of a type test.
    AsExpression() || IsExpression() => false,
    CastPattern() || WildcardPattern() || CatchClause() => false,
    // The word is the type a type alias names, a bound, or the type an
    // extension is on.
    GenericTypeAlias() || TypeParameter() || ExtensionOnClause() => false,
    // The word is an expression: the analyzer wraps it in a type literal.
    TypeLiteral() => false,
    _ => true,
  };

  /// Whether [node], the word `dynamic` among [arguments], is the value type
  /// of a written `Map<String, dynamic>`.
  ///
  /// That is the case when [arguments] are exactly two, the first of them
  /// is `String` and [node] is the second, and they are written directly on
  /// something whose type is `Map<String, dynamic>`: a type, a map literal
  /// or a call. One `dynamic` that a declaration elsewhere turns into such a
  /// map, as in `make<dynamic>()` for a `Map<String, T> make<T>()`, is not:
  /// nothing at that place spells the map.
  static bool _isValueOfJsonMap(NamedType node, TypeArgumentList arguments) {
    if (arguments.arguments case [final key, final value]) {
      if (!identical(value, node) || !_isString(key.type)) return false;
    } else {
      return false;
    }
    final type = switch (arguments.parent) {
      final NamedType owner => owner.type,
      final Expression owner => owner.staticType,
      _ => null,
    };
    if (type is! InterfaceType || !type.isDartCoreMap) return false;
    final [key, value] = type.typeArguments;
    return _isString(key) && value is DynamicType;
  }

  /// Whether [type] is the type `String`, which is not nullable.
  static bool _isString(DartType? type) =>
      type != null &&
      type.isDartCoreString &&
      type.nullabilitySuffix == NullabilitySuffix.none;

  static const _dynamicWord = 'dynamic';
}
