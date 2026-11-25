import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/token.dart';
import 'package:assay/src/configuration/configuration.dart';
import 'package:assay/src/rule_core/resolved_unit.dart';
import 'package:assay/src/rule_core/rule.dart';
import 'package:assay/src/rule_core/rule_parameters.dart';
import 'package:assay/src/rule_core/tier.dart';
import 'package:assay/src/rule_core/violation.dart';
import 'package:assay/src/rules/declared_functions.dart';
import 'package:assay/src/rules/repeated_ways.dart';
import 'package:assay/src/rules/same_code.dart';

/// Reports a function, a method or a getter made of conditions and
/// returns only, every one of which returns the same literal:
/// `if (a) return true; if (b) return true; return true;`. The
/// conditions decide nothing, and the value one of them was meant to give
/// is missing.
///
/// The body is a block of `if` statements, with or without `else`, and
/// returns, nested in blocks or not, and nothing else; its last statement
/// returns, so that it cannot end without a value; it has two returns at
/// least; and every one returns the same literal: a boolean, a number or a
/// string without interpolation. A body with any other statement is not
/// judged: in `if (cached) return true; compute(); return true;` the
/// condition decides whether the work is done. The literal `null` is left
/// to `always_returns_null`.
///
/// An override, found by the member it overrides, is not reported, nor is
/// a body that is one if/else chain whose last two branches are the same
/// code, or one `if` whose branch is the return after it, as in
/// `if (ready) return true; return true;`: `no_equal_branches` reports
/// both.
///
/// A violation covers the name of the declaration.
final class AlwaysReturnsSameConstant extends Rule {
  /// Creates the rule.
  const AlwaysReturnsSameConstant();

  @override
  String get name => 'always_returns_same_constant';

  @override
  Tier get tier => Tier.advisory;

  @override
  RuleScope get scope => RuleScope.dart;

  @override
  Preset get lowestPreset => Preset.strict;

  @override
  String get message =>
      'Every branch of this returns the same value, so its conditions '
      'decide nothing.';

  @override
  String get howToFix =>
      'Return the value a branch was meant to give, or drop the conditions '
      'and return the value once.';

  @override
  List<Violation> violationsIn(ResolvedUnit unit, RuleParameters parameters) =>
      [
        for (final function in declaredFunctionsOf(unit.unit))
          if (_returnsOneConstant(function) && !function.isOverride)
            violationAt(unit, function.name),
      ];
}

bool _returnsOneConstant(DeclaredFunction function) {
  final body = function.body;
  if (body is! BlockFunctionBody) return false;
  final statements = body.block.statements;
  if (statements.isEmpty ||
      !statements.every(_isConditionsAndReturns) ||
      !_returns(statements.last) ||
      _isOneChoiceOfSameBranches(statements)) {
    return false;
  }
  final values = {
    for (final statement in function.returns) _literalValueOf(statement),
  };
  return function.returns.length > 1 &&
      values.length == 1 &&
      values.single != null;
}

/// Whether [statement] is a return, or an `if` or a block made of such
/// statements only.
bool _isConditionsAndReturns(Statement statement) => switch (statement) {
  ReturnStatement() => true,
  Block(:final statements) => statements.every(_isConditionsAndReturns),
  IfStatement(:final thenStatement, :final elseStatement) =>
    _isConditionsAndReturns(thenStatement) &&
        (elseStatement == null || _isConditionsAndReturns(elseStatement)),
  _ => false,
};

/// Whether [statement] returns whenever it runs to its end.
bool _returns(Statement statement) => switch (statement) {
  ReturnStatement() => true,
  Block(:final statements) =>
    statements.isNotEmpty && _returns(statements.last),
  IfStatement(:final thenStatement, :final elseStatement?) =>
    _returns(thenStatement) && _returns(elseStatement),
  _ => false,
};

/// Whether [statements] are one if/else chain whose last two branches are
/// the same code, or one `if` whose branch the return after it repeats,
/// which `no_equal_branches` reports.
bool _isOneChoiceOfSameBranches(List<Statement> statements) {
  if (statements case [final IfStatement choice, ReturnStatement()]) {
    return repeatsWhatFollows(choice);
  }
  if (statements.length != 1) return false;
  final branches = <Statement>[];
  Statement? next = statements.single;
  while (next is IfStatement) {
    branches.add(next.thenStatement);
    next = next.elseStatement;
  }
  if (next == null || branches.isEmpty) return false;
  return sameCode(branches.last, next);
}

/// The value of the literal that [statement] returns, as a text that tells
/// its kind, or `null` where it returns no literal of a boolean, a number
/// or a string, or returns nothing.
String? _literalValueOf(ReturnStatement statement) {
  final value = statement.expression?.unParenthesized;
  return switch (value) {
    BooleanLiteral(value: final literal) => 'bool $literal',
    IntegerLiteral(value: final literal?) => 'number $literal',
    DoubleLiteral(value: final literal) => 'number $literal',
    SimpleStringLiteral(value: final literal) => 'string $literal',
    PrefixExpression(:final operator, :final operand)
        when operator.type == TokenType.MINUS =>
      switch (operand) {
        IntegerLiteral(value: final literal?) => 'number ${-literal}',
        DoubleLiteral(value: final literal) => 'number ${-literal}',
        _ => null,
      },
    _ => null,
  };
}
