import 'package:analysis_server_plugin/edit/change_builder/change_builder.dart';
import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/token.dart';
import 'package:analyzer/dart/ast/visitor.dart';
import 'package:analyzer/dart/element/element.dart';
import 'package:assay/src/configuration/configuration.dart' show Preset;
import 'package:assay/src/rule_core/resolved_unit.dart';
import 'package:assay/src/rule_core/rule.dart';
import 'package:assay/src/rule_core/rule_fix.dart';
import 'package:assay/src/rule_core/rule_parameters.dart';
import 'package:assay/src/rule_core/sdk_diagnostic.dart';
import 'package:assay/src/rule_core/tier.dart';
import 'package:assay/src/rule_core/violation.dart';
import 'package:assay/src/rules/list_item_deletion.dart';
import 'package:assay/src/rules/repeatable.dart';
import 'package:assay/src/rules/same_code.dart';

/// The SDK lint that asks for null-aware elements, spreads among them.
const _useNullAwareElements = SdkDiagnostic.lint(
  'use_null_aware_elements',
  since: SdkRelease(3, 12),
);

/// Reports an element of a collection literal that spreads a value only
/// where it is not null: `[if (extra != null) ...extra]`, which
/// `[...?extra]` says.
///
/// The null-aware spread adds nothing for a null value and the elements
/// of any other, as the test and the spread do, and reads the value once.
///
/// Reported in a list, a set or a map, where the `if` has no `else`, its
/// condition is `value != null` or `null != value`, and it spreads that
/// same value, with or without a `!` after it. The value must be
/// repeatable, such as a local variable, a parameter or a final field:
/// a getter written in the source or a call may give another value the
/// second time, which the one read of `...?` would not see.
///
/// A violation covers the `if` element. Its fix writes the null-aware
/// spread in its place, where no comment stands in it.
///
/// From Dart 3.12 on, the SDK lint `use_null_aware_elements` reports such
/// a spread as well where a project switches it on, as the recommended
/// preset does, and the rule leaves the place to it. The lint reports the
/// spread of a local variable or a parameter written as its bare name, and
/// of a getter, a field among them, written as its bare name with a `!`,
/// in a library whose language version has null-aware elements. It leaves
/// out the other forms the rule reports: a `!` after a local variable or a
/// parameter, a value in brackets or after `this.` or another prefix, and
/// a private field that the test promotes; there, and in a library of an
/// earlier language version, the rule reports on every SDK.
final class NullGuardedSpread extends Rule {
  /// Creates the rule.
  const NullGuardedSpread();

  @override
  String get name => 'null_guarded_spread';

  @override
  Tier get tier => Tier.advisory;

  @override
  RuleScope get scope => RuleScope.dart;

  @override
  Preset get lowestPreset => Preset.recommended;

  @override
  String get message =>
      'This tests a value for null only to spread it, which the null-aware '
      'spread does by itself.';

  @override
  String get howToFix => "Spread the value with '...?' and drop the test.";

  @override
  RuleFix get fix => const RuleFix(
    description: "Use '...?'",
    write: _rewrite,
    isAvailableAt: _isRewritable,
  );

  @override
  SdkDiagnostic get reportedBySdk => _useNullAwareElements;

  @override
  List<Violation> violationsIn(ResolvedUnit unit, RuleParameters parameters) {
    final guards = <IfElement>[];
    unit.unit.accept(_NullGuardedSpreads(guards));
    final hasNullAwareElements = unit.unit.featureSet.isEnabled(
      .null_aware_elements,
    );
    return [
      for (final guard in guards)
        violationAt(
          unit,
          guard,
          isOutsideSdkDiagnostic:
              !hasNullAwareElements || !_isOfSdkLint(guard.thenElement),
        ),
    ];
  }
}

/// Whether the SDK lint of null-aware elements reports the spread [spread]
/// of an element the rule reports: the spread value is the bare name of a
/// local variable or a parameter, or the bare name of a getter with a `!`.
bool _isOfSdkLint(CollectionElement spread) => switch (spread) {
  SpreadElement(expression: SimpleIdentifier(:final element)) =>
    element is LocalVariableElement || element is FormalParameterElement,
  SpreadElement(
    expression: PostfixExpression(
      operand: SimpleIdentifier(:final element),
      :final operator,
    ),
  ) =>
    operator.type == TokenType.BANG && element is GetterElement,
  _ => false,
};

/// Collects each `if` element that only spreads the value it tests for
/// null.
final class _NullGuardedSpreads extends RecursiveAstVisitor<void> {
  _NullGuardedSpreads(this._guards);

  final List<IfElement> _guards;

  @override
  void visitIfElement(IfElement node) {
    if (_spreadValueOf(node) != null) _guards.add(node);
    super.visitIfElement(node);
  }
}

/// The value that [node] tests for null and spreads, or `null` where
/// [node] is any other `if` element.
Expression? _spreadValueOf(IfElement node) {
  final spread = node.thenElement;
  if (node.caseClause != null ||
      node.elseElement != null ||
      spread is! SpreadElement ||
      spread.isNullAware) {
    return null;
  }
  final tested = _testedForNull(node.expression);
  if (tested == null || !isRepeatable(tested)) return null;
  final spreadValue = spread.expression.unParenthesized;
  final spreadOne =
      spreadValue is PostfixExpression &&
          spreadValue.operator.type == TokenType.BANG
      ? spreadValue.operand.unParenthesized
      : spreadValue;
  return sameCode(spreadOne, tested) ? tested : null;
}

/// The value that [condition] tests to be not null, or `null` where
/// [condition] is no such test.
Expression? _testedForNull(Expression condition) {
  final test = condition.unParenthesized;
  if (test is! BinaryExpression || test.operator.type != TokenType.BANG_EQ) {
    return null;
  }
  final left = test.leftOperand.unParenthesized;
  final right = test.rightOperand.unParenthesized;
  return switch ((left, right)) {
    (NullLiteral(), NullLiteral()) => null,
    (NullLiteral(), _) => right,
    (_, NullLiteral()) => left,
    _ => null,
  };
}

/// The `if` element of the violation at [site] with the value it spreads,
/// or `null` where it is no such element or a comment stands in it.
(IfElement, Expression)? _guardAt(FixSite site) {
  final node = site.unit.unit.nodeCovering(
    offset: site.offset,
    length: site.length,
  );
  if (node is! IfElement || node.offset != site.offset) return null;
  final value = _spreadValueOf(node);
  if (value == null || hasCommentInside(node.sourceRange, node.beginToken)) {
    return null;
  }
  return (node, value);
}

bool _isRewritable(FixSite site) => _guardAt(site) != null;

void _rewrite(FixSite site, DartFileEditBuilder builder) {
  if (_guardAt(site) case (final guard, final value)) {
    final text = site.unit.content.substring(value.offset, value.end);
    builder.addSimpleReplacement(guard.sourceRange, '...?$text');
  }
}
