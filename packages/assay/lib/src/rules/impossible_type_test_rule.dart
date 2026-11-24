import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/visitor.dart';
import 'package:analyzer/dart/element/element.dart';
import 'package:analyzer/dart/element/nullability_suffix.dart';
import 'package:analyzer/dart/element/type.dart';
import 'package:assay/src/configuration/configuration.dart';
import 'package:assay/src/rule_core/resolved_unit.dart';
import 'package:assay/src/rule_core/rule.dart';
import 'package:assay/src/rule_core/rule_parameters.dart';
import 'package:assay/src/rule_core/tier.dart';
import 'package:assay/src/rule_core/violation.dart';

/// Reports each type test and cast that no value can pass: an `is` that is
/// always false, an `is!` that is always true, an `as` that always throws,
/// and a `whereType` or a `cast` of an iterable whose elements can never
/// have the type named.
///
/// That two types are unrelated is not enough, since a third class can
/// implement both. The rule reports only where one of the two types is
/// closed, so that the classes of its values are known: `String`, `bool`,
/// `int`, `double` and an enum that is not generic. A value of a closed type
/// has another type only where that type is one of its supertypes, and a
/// value of another type is of a closed type only where the closed type is
/// a subtype of it: `count is String` on an `int`, `name as Color` on a
/// `String` and `codes.whereType<int>()` on strings can never succeed.
///
/// The rule stays silent where it cannot know:
///
/// - between `int` and `double`, as on the web every number is both;
/// - on a type variable, an extension type, `FutureOr`, `dynamic`, a
///   function type or a record, whose values are not known by their class;
/// - where both sides can be null, as then null passes.
///
/// A type test that is always true is the analyzer's, and a pattern that
/// never matches is the analyzer's as well. A violation covers the test,
/// the cast or the name of the method.
final class ImpossibleTypeTest extends Rule {
  /// Creates the rule.
  const ImpossibleTypeTest();

  @override
  String get name => 'impossible_type_test';

  @override
  Tier get tier => Tier.blocking;

  @override
  RuleScope get scope => RuleScope.dart;

  @override
  Preset get lowestPreset => Preset.recommended;

  @override
  String get message =>
      'No value of this static type can have the type tested or cast to, '
      'so the test always gives the same answer or the cast always throws.';

  @override
  String get howToFix =>
      'Test or cast for a type that the value can have, or fix the type of '
      'the value where it changed.';

  @override
  List<Violation> violationsIn(ResolvedUnit unit, RuleParameters parameters) {
    final places = <AstNode>[];
    unit.unit.accept(_ImpossibleTestCollector(places, unit));
    return [for (final place in places) violationAt(unit, place)];
  }
}

/// Collects each type test, cast, `whereType` and `cast` that no value can
/// pass.
final class _ImpossibleTestCollector extends RecursiveAstVisitor<void> {
  _ImpossibleTestCollector(this._places, this._unit);

  final List<AstNode> _places;
  final ResolvedUnit _unit;

  @override
  void visitIsExpression(IsExpression node) {
    if (_neverHolds(node.expression.staticType, node.type.type)) {
      _places.add(node);
    }
    super.visitIsExpression(node);
  }

  @override
  void visitAsExpression(AsExpression node) {
    if (_neverHolds(node.expression.staticType, node.type.type)) {
      _places.add(node);
    }
    super.visitAsExpression(node);
  }

  @override
  void visitMethodInvocation(MethodInvocation node) {
    final element = node.methodName.element;
    final named = node.typeArguments?.arguments;
    if ((node.methodName.name == 'whereType' ||
            node.methodName.name == 'cast') &&
        element is MethodElement &&
        element.library.isDartCore &&
        named != null &&
        named.length == 1 &&
        _neverHolds(_elementTypeOf(node.realTarget), named.single.type)) {
      _places.add(node.methodName);
    }
    super.visitMethodInvocation(node);
  }

  /// The type of the elements of [target] where it is an iterable.
  DartType? _elementTypeOf(Expression? target) {
    final type = target?.staticType;
    if (type is! InterfaceType) return null;
    return type
        .asInstanceOf(_unit.typeProvider.iterableElement)
        ?.typeArguments
        .single;
  }

  /// Whether no value of [valueType] can have [tested], so that a test of
  /// the one for the other always fails.
  bool _neverHolds(DartType? valueType, DartType? tested) {
    if (valueType == null || tested == null) return false;
    if (_canBeNull(valueType) && _canBeNull(tested)) return false;
    final value = _knownClassType(valueType);
    final other = _knownClassType(tested);
    return value != null && other != null && _areDisjoint(value, other);
  }

  /// Whether no value has both [value] and [other], of which one must be
  /// closed for the rule to tell.
  bool _areDisjoint(InterfaceType value, InterfaceType other) {
    if (!_isClosed(value) && !_isClosed(other)) return false;
    if (_isNumber(value) && _isNumber(other)) return false;
    final system = _unit.typeSystem;
    return !system.isSubtypeOf(value, other) &&
        !system.isSubtypeOf(other, value);
  }

  bool _canBeNull(DartType type) =>
      type.nullabilitySuffix != NullabilitySuffix.none || type is DynamicType;

  /// [type] without its `?`, where its values are known by their class: an
  /// interface type that is neither `FutureOr`, nor `Null`, nor an
  /// extension type. `null` otherwise.
  InterfaceType? _knownClassType(DartType type) {
    if (type is! InterfaceType ||
        type.isDartAsyncFutureOr ||
        type.isDartCoreNull ||
        type.element is ExtensionTypeElement) {
      return null;
    }
    return _unit.typeSystem.promoteToNonNull(type) as InterfaceType;
  }

  /// Whether no class but [type]'s own and those of the SDK behind it can
  /// have values of [type].
  static bool _isClosed(InterfaceType type) {
    final element = type.element;
    return type.isDartCoreString ||
        type.isDartCoreBool ||
        _isNumber(type) ||
        (element is EnumElement && element.typeParameters.isEmpty);
  }

  static bool _isNumber(InterfaceType type) =>
      type.isDartCoreInt || type.isDartCoreDouble;
}
