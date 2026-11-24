import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/element/nullability_suffix.dart';
import 'package:analyzer/dart/element/type.dart';
import 'package:assay/src/configuration/configuration.dart';
import 'package:assay/src/rule_core/resolved_unit.dart';
import 'package:assay/src/rule_core/rule.dart';
import 'package:assay/src/rule_core/rule_parameters.dart';
import 'package:assay/src/rule_core/tier.dart';
import 'package:assay/src/rule_core/violation.dart';
import 'package:assay/src/rules/declared_functions.dart';

/// Reports a function, a method or a getter whose return type may be null
/// and that returns `null` on every way out: `String? label() => null;`.
/// Its callers test for a value that never comes, and the declared type
/// says that one can.
///
/// The return type must be written and be nullable: `T?`, or for an
/// `async` function a `Future<T?>` or a `FutureOr<T?>`; `dynamic`, `void`,
/// `Null` and a type parameter are not judged. Every `return` of the body
/// returns the literal `null` or nothing, and an expression body is the
/// literal `null`.
///
/// Where the null is the point, the declaration is not reported:
///
/// - an override, found by the member it overrides and not by the
///   annotation, and a member of an instance of a class or a mixin that
///   another class may extend, a default that a subclass replaces;
/// - a function or a method that the file names other than in a call,
///   given as a callback whose type asks for a result that may be null;
/// - a body that holds a `TODO` or a `FIXME` comment, a placeholder.
///
/// A violation covers the name of the declaration.
final class AlwaysReturnsNull extends Rule {
  /// Creates the rule.
  const AlwaysReturnsNull();

  @override
  String get name => 'always_returns_null';

  @override
  Tier get tier => Tier.advisory;

  @override
  RuleScope get scope => RuleScope.dart;

  @override
  Preset get lowestPreset => Preset.strict;

  @override
  String get message =>
      'This returns null on every way out, though its type says it can '
      'give a value.';

  @override
  String get howToFix =>
      'Return the value it was meant to give, or make it return void and '
      'drop the tests of its result.';

  @override
  List<Violation> violationsIn(ResolvedUnit unit, RuleParameters parameters) {
    final tornOff = tornOffIn(unit.unit);
    return [
      for (final function in declaredFunctionsOf(unit.unit))
        if (_returnsOnlyNull(function) &&
            !function.isOverride &&
            !function.isOverridable &&
            !tornOff.contains(function.element.baseElement) &&
            !function.holdsMarkerComment(const ['TODO', 'FIXME']))
          violationAt(unit, function.name),
    ];
  }
}

bool _returnsOnlyNull(DeclaredFunction function) {
  if (!_mayBeNull(function)) return false;
  final body = function.body;
  if (body is ExpressionFunctionBody) return _isNull(body.expression);
  final returns = function.returns;
  return returns.isNotEmpty &&
      returns.every((statement) {
        final value = statement.expression;
        return value == null || _isNull(value);
      });
}

bool _isNull(Expression expression) =>
    expression.unParenthesized is NullLiteral;

/// Whether the value that [function] gives may be null by its written
/// return type.
bool _mayBeNull(DeclaredFunction function) {
  final written = function.returnType;
  final value = function.body.isAsynchronous
      ? _futureValueOf(written)
      : written;
  return value != null &&
      value.nullabilitySuffix == NullabilitySuffix.question &&
      value is! TypeParameterType &&
      value is! InvalidType &&
      !value.isDartCoreNull;
}

/// The type of the value of the future [type] is, or `null` where it is
/// no `Future` and no `FutureOr`.
DartType? _futureValueOf(DartType? type) =>
    type is InterfaceType &&
        (type.isDartAsyncFuture || type.isDartAsyncFutureOr)
    ? type.typeArguments.firstOrNull
    : null;
