import 'package:analysis_server_plugin/edit/change_builder/change_builder.dart';
import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/precedence.dart';
import 'package:analyzer/dart/ast/token.dart';
import 'package:analyzer/dart/ast/visitor.dart';
import 'package:analyzer/source/source_range.dart';
import 'package:assay/src/configuration/configuration.dart' show Preset;
import 'package:assay/src/rule_core/resolved_unit.dart';
import 'package:assay/src/rule_core/rule.dart';
import 'package:assay/src/rule_core/rule_fix.dart';
import 'package:assay/src/rule_core/rule_parameters.dart';
import 'package:assay/src/rule_core/tier.dart';
import 'package:assay/src/rule_core/violation.dart';
import 'package:assay/src/rules/statement_unwrapping.dart';
import 'package:assay/src/rules/substituted_text.dart';

/// Reports `remainder` of an `int` or a `num` whose receiver is a
/// subtraction or a negation: `(index - 1).remainder(count)`, the step
/// back through a list that wraps around at its start.
///
/// `remainder` keeps the sign of the number it is called on, so where the
/// subtraction falls below zero it gives a negative result: `-1`, where
/// wrapping around wanted `count - 1`, the last place. An index read with
/// it throws. `%` gives a result from zero up to the divisor.
///
/// A `remainder` of any other receiver, and of a `double`, is left alone,
/// and so is one compared with `0` by `==` or `!=`, a test of divisibility
/// or of parity, whatever the sign: `(a - b).remainder(2) == 0`. A
/// comparison with any other value is reported, since a negative remainder
/// misses it: `(a - b).remainder(2) == 1` is false for a negative odd
/// difference.
///
/// A violation covers the call. Its fix writes `%` instead:
/// `(index - 1).remainder(count)` becomes `(index - 1) % count`, the
/// divisor in brackets where it binds as loosely as `%` or more, and the
/// whole in brackets where its place binds more tightly, which an index
/// does not.
final class RemainderForWrapping extends Rule {
  /// Creates the rule.
  const RemainderForWrapping();

  @override
  String get name => 'remainder_for_wrapping';

  @override
  Tier get tier => Tier.advisory;

  @override
  RuleScope get scope => RuleScope.dart;

  @override
  Preset get lowestPreset => Preset.recommended;

  @override
  String get message =>
      "'remainder' keeps the sign of the number it is called on, so where "
      'this difference is below zero it gives a negative result, not one '
      'counted back from the divisor.';

  @override
  String get howToFix =>
      "Use '%', which gives a result from 0 up to the divisor: "
      "'(index - 1) % count'.";

  @override
  RuleFix get fix => const RuleFix(
    description: "Use '%'",
    write: _useModulo,
    isAvailableAt: _isRewritable,
  );

  @override
  List<Violation> violationsIn(ResolvedUnit unit, RuleParameters parameters) {
    final calls = <MethodInvocation>[];
    unit.unit.accept(_SignedRemainders(calls));
    return [for (final call in calls) violationAt(unit, call)];
  }
}

/// Collects each `remainder` of an `int` or a `num` whose receiver is a
/// subtraction or a negation.
final class _SignedRemainders extends RecursiveAstVisitor<void> {
  _SignedRemainders(this._calls);

  final List<MethodInvocation> _calls;

  @override
  void visitMethodInvocation(MethodInvocation node) {
    if (_isSignedRemainder(node) && !_isComparedWithZero(node)) {
      _calls.add(node);
    }
    super.visitMethodInvocation(node);
  }
}

/// Whether [call], with the parentheses around it, is compared with the
/// literal `0` by `==` or `!=`: a test of divisibility or of parity, which
/// the sign of the remainder does not change.
bool _isComparedWithZero(MethodInvocation call) {
  AstNode outer = call;
  while (outer.parent is ParenthesizedExpression) {
    outer = outer.parent ?? outer;
  }
  final comparison = outer.parent;
  if (comparison is! BinaryExpression ||
      (comparison.operator.type != TokenType.EQ_EQ &&
          comparison.operator.type != TokenType.BANG_EQ)) {
    return false;
  }
  final other = identical(comparison.leftOperand, outer)
      ? comparison.rightOperand
      : comparison.leftOperand;
  return switch (other.unParenthesized) {
    IntegerLiteral(:final value) => value == 0,
    _ => false,
  };
}

/// Whether [call] is a `remainder` of `dart:core`, of an `int` or a `num`
/// that a subtraction or a negation gives.
bool _isSignedRemainder(MethodInvocation call) {
  final receiver = call.target;
  if (call.methodName.name != 'remainder' ||
      receiver == null ||
      call.isCascaded ||
      !(call.methodName.element?.library?.isDartCore ?? false)) {
    return false;
  }
  final type = receiver.staticType;
  if (type == null || !(type.isDartCoreInt || type.isDartCoreNum)) {
    return false;
  }
  return switch (receiver.unParenthesized) {
    BinaryExpression(:final operator) ||
    PrefixExpression(:final operator) => operator.type == TokenType.MINUS,
    _ => false,
  };
}

/// The call of the violation at [site] with its divisor, where it has one
/// positional argument, is not null-aware and no comment stands in it.
(MethodInvocation, Expression)? _remainderAt(FixSite site) {
  final node = site.unit.unit.nodeCovering(
    offset: site.offset,
    length: site.length,
  );
  if (node is! MethodInvocation ||
      node.offset != site.offset ||
      node.length != site.length ||
      node.isNullAware ||
      hasCommentBetween(node.beginToken.next ?? node.endToken, node.endToken)) {
    return null;
  }
  return switch (node.argumentList.arguments) {
    [final Expression divisor] => (node, divisor),
    _ => null,
  };
}

bool _isRewritable(FixSite site) => _remainderAt(site) != null;

void _useModulo(FixSite site, DartFileEditBuilder builder) {
  final found = _remainderAt(site);
  final receiver = found?.$1.target;
  if (found == null || receiver == null) return;
  final (call, divisor) = found;
  final content = site.unit.content;
  final divisorText = content.substring(divisor.offset, divisor.end);
  final text =
      '${content.substring(receiver.offset, receiver.end)} % '
      '${divisor.precedence > Precedence.multiplicative ? divisorText : '($divisorText)'}';
  final place = call.parent;
  builder.addSimpleReplacement(
    SourceRange(call.offset, call.length),
    place is IndexExpression && place.index == call
        ? text
        : substitutedText(call, text, .multiplicative),
  );
}
