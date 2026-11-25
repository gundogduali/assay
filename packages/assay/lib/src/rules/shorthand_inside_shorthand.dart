import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/visitor.dart';
import 'package:assay/src/configuration/configuration.dart' show Preset;
import 'package:assay/src/rule_core/resolved_unit.dart';
import 'package:assay/src/rule_core/rule.dart';
import 'package:assay/src/rule_core/rule_parameters.dart';
import 'package:assay/src/rule_core/tier.dart';
import 'package:assay/src/rule_core/violation.dart';

/// Reports a call written as a dot shorthand that is an argument of
/// another call written as one: `.all(.circular(8))`,
/// `.from(.parse(text))`. Each shorthand takes its type from what the
/// parameter it is passed to expects, so with two of them in a row no
/// type is named anywhere on the line, and a reader has to look up two
/// signatures to know what is built.
///
/// One level is what shorthands are for and is left alone, and so is a
/// shorthand that only names a value, `.center` or `.zero`, whatever it
/// is passed to: an enum value or a constant reads well without its
/// type. A call inside a function literal that is an argument is not
/// reported either.
///
/// A violation covers the inner shorthand call. There is no fix: which of
/// the two types to write out is the author's choice.
final class ShorthandInsideShorthand extends Rule {
  /// Creates the rule.
  const ShorthandInsideShorthand();

  @override
  String get name => 'shorthand_inside_shorthand';

  @override
  Tier get tier => Tier.advisory;

  @override
  RuleScope get scope => RuleScope.dart;

  @override
  Preset get lowestPreset => Preset.strict;

  @override
  String get message =>
      'This shorthand call is an argument of another shorthand call, so no '
      'type is named for either.';

  @override
  String get howToFix =>
      'Write the type of the inner or of the outer call out in full.';

  @override
  List<Violation> violationsIn(ResolvedUnit unit, RuleParameters parameters) {
    final calls = <Expression>[];
    unit.unit.accept(_NestedShorthands(calls));
    return [for (final call in calls) violationAt(unit, call)];
  }
}

/// Collects each shorthand call that is an argument of a shorthand call.
final class _NestedShorthands extends RecursiveAstVisitor<void> {
  _NestedShorthands(this._calls);

  final List<Expression> _calls;

  @override
  void visitDotShorthandInvocation(DotShorthandInvocation node) {
    _collectFrom(node.argumentList);
    super.visitDotShorthandInvocation(node);
  }

  @override
  void visitDotShorthandConstructorInvocation(
    DotShorthandConstructorInvocation node,
  ) {
    _collectFrom(node.argumentList);
    super.visitDotShorthandConstructorInvocation(node);
  }

  void _collectFrom(ArgumentList arguments) {
    for (final argument in arguments.arguments) {
      final call = argument.argumentExpression.unParenthesized;
      if (_isShorthandCall(call)) _calls.add(call);
    }
  }

  static bool _isShorthandCall(Expression expression) =>
      expression is DotShorthandInvocation ||
      expression is DotShorthandConstructorInvocation;
}
