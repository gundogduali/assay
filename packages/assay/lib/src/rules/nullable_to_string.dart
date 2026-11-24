import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/token.dart';
import 'package:analyzer/dart/ast/visitor.dart';
import 'package:analyzer/dart/element/element.dart';
import 'package:analyzer/dart/element/type.dart';
import 'package:assay/src/configuration/configuration.dart';
import 'package:assay/src/rule_core/resolved_unit.dart';
import 'package:assay/src/rule_core/rule.dart';
import 'package:assay/src/rule_core/rule_parameters.dart';
import 'package:assay/src/rule_core/tier.dart';
import 'package:assay/src/rule_core/violation.dart';
import 'package:assay/src/rules/default_to_string.dart';
import 'package:assay/src/rules/null_test_guards.dart';
import 'package:assay/src/rules/stringified_async_value.dart';
import 'package:assay/src/rules/value_text.dart';

/// Reports a value that may be `null` made text: `'Hello, $name'` or
/// `count.toString()` where `name` is a `String?` and `count` an `int?`.
/// Where the value is `null`, the text reads "null", in a label, a path or
/// a message to the user.
///
/// It is silent where "null" is the right text: in an argument of a call
/// that writes to a log (`print`, `debugPrint`, a function or a method
/// named `log`, a method of a logger, a value whose class is named
/// `Logger` or ends so, and a function or a method that [loggingCalls]
/// names), in an `assert`, in a `throw`, in an argument of the
/// constructor of an exception or an error and in the members of its
/// class, and in a `toString`. A value that a null test before it guards,
/// such as a field in `price != null ? '$price' : ''`, which the test does
/// not promote, is not reported. A call of
/// `toString` with `?.` is not reported, nor a value of the type
/// `dynamic`, nor a value that `stringified_async_value` or
/// `default_to_string` reports. A violation covers the value or the call.
final class NullableToString extends Rule {
  /// Creates the rule.
  const NullableToString();

  /// The rule parameter that names further functions and methods that
  /// write their arguments to a log.
  static const StringListRuleParameter loggingCalls = loggingCallsParameter;

  @override
  String get name => 'nullable_to_string';

  @override
  Tier get tier => Tier.advisory;

  @override
  RuleScope get scope => RuleScope.dart;

  @override
  Preset get lowestPreset => Preset.strict;

  @override
  String get message =>
      'This value may be null, and a null is made the text "null" here.';

  @override
  String get howToFix =>
      "Give the text for a missing value, for example with '??', or check "
      'the value for null first.';

  @override
  RuleParameterSchema get parameterSchema =>
      const RuleParameterSchema([loggingCalls]);

  @override
  List<Violation> violationsIn(ResolvedUnit unit, RuleParameters parameters) {
    final further = parameters.valueOf(loggingCalls).toSet();
    final found = <Expression>[];
    unit.unit.accept(_NullableTexts(found, unit, further));
    return [for (final expression in found) violationAt(unit, expression)];
  }
}

/// Collects each value that may be null made text where "null" is not
/// the right text.
final class _NullableTexts extends RecursiveAstVisitor<void> {
  _NullableTexts(this._found, this._unit, this._further);

  final List<Expression> _found;
  final ResolvedUnit _unit;
  final Set<String> _further;

  @override
  void visitInterpolationExpression(InterpolationExpression node) {
    if (_mayBeNull(node.expression) &&
        !interpolatesAsyncValue(node) &&
        !interpolatesDefaultText(node, _unit) &&
        !_nullIsRightText(node)) {
      _found.add(node.expression);
    }
    super.visitInterpolationExpression(node);
  }

  @override
  void visitMethodInvocation(MethodInvocation node) {
    if (node.methodName.name == 'toString' &&
        node.operator?.type == TokenType.PERIOD &&
        _mayBeNull(node.realTarget) &&
        !callsToStringOfAsyncValue(node) &&
        !callsDefaultToString(node, _unit) &&
        !_nullIsRightText(node)) {
      _found.add(node);
    }
    super.visitMethodInvocation(node);
  }

  /// Whether [value] may be null where it is made text: its type is
  /// nullable, and no null test before it says it is not null there.
  bool _mayBeNull(Expression? value) {
    final type = value?.staticType;
    return value != null &&
        type != null &&
        !_saysNothing(type) &&
        _unit.typeSystem.isNullable(type) &&
        !_isGroupOfMatch(value) &&
        !isGuardedValue(value);
  }

  /// Whether [type] says nothing of the value, `dynamic` or `Object?`, so
  /// that its text is whatever the value is, `null` included.
  static bool _saysNothing(DartType type) =>
      type is DynamicType || type.isDartCoreObject || type.isDartCoreNull;

  /// Whether [value] is a group of a match of a regular expression,
  /// `match[1]` or `match.group(1)`, or a member of one read with `?.`:
  /// it is null only for a group that the pattern may skip, which its
  /// author knows.
  static bool _isGroupOfMatch(Expression value) {
    final (target, member) = switch (value.unParenthesized) {
      IndexExpression(:final realTarget) => (realTarget, '[]'),
      MethodInvocation(:final realTarget, :final methodName) => (
        realTarget,
        methodName.name,
      ),
      PropertyAccess(:final realTarget, :final propertyName) => (
        realTarget,
        propertyName.name,
      ),
      _ => (null, ''),
    };
    if (target == null) return false;
    final type = target.staticType;
    if (const {'[]', 'group'}.contains(member) &&
        type is InterfaceType &&
        [type, ...type.element.allSupertypes].any(_isMatch)) {
      return true;
    }
    return _isNullAware(value.unParenthesized) && _isGroupOfMatch(target);
  }

  static bool _isNullAware(Expression access) {
    final operator = switch (access) {
      MethodInvocation(:final operator) => operator,
      PropertyAccess(:final operator) => operator,
      _ => null,
    };
    return operator?.type == TokenType.QUESTION_PERIOD;
  }

  static bool _isMatch(InterfaceType type) =>
      type.element.name == 'Match' && type.element.library.isDartCore;

  /// Whether [node] is where "null" is the right text for a missing value.
  bool _nullIsRightText(AstNode node) =>
      isInToString(node) ||
      isInLoggingCall(node, _further) ||
      node.thisOrAncestorMatching(_isForErrors) != null;

  /// Whether [node] is an `assert`, a `throw`, an argument list of the
  /// constructor of an exception or an error, or the declaration of the
  /// class of one, whose members make its message.
  static bool _isForErrors(AstNode node) => switch (node) {
    Assertion() || ThrowExpression() => true,
    ArgumentList(parent: InstanceCreationExpression(:final constructorName)) =>
      _isErrorClass(constructorName.type.element),
    ClassDeclaration(:final declaredFragment) => _isErrorClass(
      declaredFragment?.element,
    ),
    _ => false,
  };

  static bool _isErrorClass(Element? element) =>
      element is InterfaceElement &&
      [element.thisType, ...element.allSupertypes].any(_isErrorType);

  static bool _isErrorType(InterfaceType type) =>
      type.element.library.isDartCore &&
      const {'Exception', 'Error'}.contains(type.element.name);
}
