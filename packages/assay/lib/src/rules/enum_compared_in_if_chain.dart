import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/token.dart';
import 'package:analyzer/dart/ast/visitor.dart';
import 'package:analyzer/dart/element/element.dart';
import 'package:analyzer/dart/element/type.dart';
import 'package:assay/src/configuration/configuration.dart' show Preset;
import 'package:assay/src/rule_core/resolved_unit.dart';
import 'package:assay/src/rule_core/rule.dart';
import 'package:assay/src/rule_core/rule_parameters.dart';
import 'package:assay/src/rule_core/tier.dart';
import 'package:assay/src/rule_core/violation.dart';
import 'package:assay/src/rules/repeatable.dart';
import 'package:assay/src/rules/same_code.dart';

/// Reports a chain of `if` and `else if` statements that compares one
/// value of an enum with the values of the enum, one branch for each:
/// `if (mode == Mode.dark) … else if (mode == Mode.light) …`, which a
/// switch says.
///
/// A switch on an enum names each value once, and the compiler tells
/// which values it does not handle; a chain of comparisons says nothing
/// when a value is added to the enum, which then falls into the last
/// `else`, or through every branch.
///
/// Reported where the chain has at least two conditions, each of them a
/// comparison with `==` of the value with a value of the enum, or such
/// comparisons joined by `||`, and the value is the same in all of them
/// and repeatable, such as a local variable, a parameter or a final
/// field: a value read through a getter or a call may change from one
/// condition to the next, which one switch would not see. A chain in
/// which any condition tests something else, and an if-case, are not
/// reported; nor is a chain that is the `else` of an `if` before it,
/// whose condition is not part of it.
///
/// A violation covers the head of the chain, from `if` to the bracket
/// that closes its condition. There is no fix: which branch becomes the
/// default, and whether the switch can give a value, are choices of the
/// writer.
final class EnumComparedInIfChain extends Rule {
  /// Creates the rule.
  const EnumComparedInIfChain();

  @override
  String get name => 'enum_compared_in_if_chain';

  @override
  Tier get tier => Tier.advisory;

  @override
  RuleScope get scope => RuleScope.dart;

  @override
  Preset get lowestPreset => Preset.strict;

  @override
  String get message =>
      'This chain of ifs compares one enum value with the values of its '
      'enum, which a switch does and checks for values it misses.';

  @override
  String get howToFix =>
      'Write a switch on the value, with a case for each value of the enum.';

  @override
  List<Violation> violationsIn(ResolvedUnit unit, RuleParameters parameters) {
    final heads = <IfStatement>[];
    unit.unit.accept(_EnumChains(heads));
    return [
      for (final head in heads)
        violationBetween(unit, head.ifKeyword, head.rightParenthesis),
    ];
  }
}

/// Collects the head of each chain of `if` statements that compares one
/// enum value.
final class _EnumChains extends RecursiveAstVisitor<void> {
  _EnumChains(this._heads);

  final List<IfStatement> _heads;

  @override
  void visitIfStatement(IfStatement node) {
    final parent = node.parent;
    final isElseOfAnother =
        parent is IfStatement && parent.elseStatement == node;
    if (!isElseOfAnother && _comparesOneEnumValue(node)) _heads.add(node);
    super.visitIfStatement(node);
  }
}

/// Whether the chain that starts at [head] has two conditions or more,
/// each of them comparisons of one repeatable enum value.
bool _comparesOneEnumValue(IfStatement head) {
  final compared = <Expression>[];
  var conditions = 0;
  for (IfStatement? link = head; link != null; link = _nextOf(link)) {
    if (link.caseClause != null ||
        !_collectCompared(link.expression, compared)) {
      return false;
    }
    conditions++;
  }
  if (conditions < 2) return false;
  final first = compared.first;
  return _isEnumTyped(first.staticType) &&
      isRepeatable(first) &&
      compared.every((value) => sameCode(value, first));
}

/// The `if` statement that is the `else` of [link], or `null` where there
/// is none.
IfStatement? _nextOf(IfStatement link) => switch (link.elseStatement) {
  final IfStatement next => next,
  _ => null,
};

/// Adds the value that [condition] compares with values of an enum to
/// [compared], and says whether [condition] is such a comparison or such
/// comparisons joined by `||`.
bool _collectCompared(Expression condition, List<Expression> compared) {
  final test = condition.unParenthesized;
  if (test is! BinaryExpression) return false;
  if (test.operator.type == TokenType.BAR_BAR) {
    return _collectCompared(test.leftOperand, compared) &&
        _collectCompared(test.rightOperand, compared);
  }
  if (test.operator.type != TokenType.EQ_EQ) return false;
  final left = test.leftOperand.unParenthesized;
  final right = test.rightOperand.unParenthesized;
  final value = _isEnumValue(right)
      ? left
      : _isEnumValue(left)
      ? right
      : null;
  if (value == null) return false;
  compared.add(value);
  return true;
}

/// Whether [expression] names a value of an enum.
bool _isEnumValue(Expression expression) {
  final element = switch (expression) {
    SimpleIdentifier(:final element) => element,
    PrefixedIdentifier(:final element) => element,
    PropertyAccess(:final propertyName) => propertyName.element,
    DotShorthandPropertyAccess(:final propertyName) => propertyName.element,
    _ => null,
  };
  return element is GetterElement &&
      switch (element.variable) {
        FieldElement(:final isEnumConstant) => isEnumConstant,
        _ => false,
      };
}

/// Whether [type] is the type of an enum, nullable or not.
bool _isEnumTyped(DartType? type) =>
    type is InterfaceType && type.element is EnumElement;
