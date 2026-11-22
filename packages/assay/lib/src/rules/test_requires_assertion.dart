import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/visitor.dart';
import 'package:assay/src/rule_core/resolved_unit.dart';
import 'package:assay/src/rule_core/rule.dart';
import 'package:assay/src/rule_core/rule_parameters.dart';
import 'package:assay/src/rule_core/tier.dart';
import 'package:assay/src/rule_core/violation.dart';

/// Reports each test whose body makes no assertion.
///
/// A test is a call of one of the [testFunctions] by its bare name, with at
/// least one function literal among its arguments: `test('adds', () { … })`.
/// The function literals are the body of the test. A call that hands its
/// body over by name, or a call of a method of that name on an object, is not
/// taken for a test.
///
/// The body makes an assertion when it holds, at any depth, a call whose name
/// matches one of the [assertionPatterns]: in a loop, in a callback, in a
/// local function. The name of a call is the name directly before its
/// argument list, whatever stands before that name, and it is matched as it
/// is written and without its leading underscores: `_expectSilent` matches
/// `expect*`. An `assert` statement is a call of the name `assert`. A name
/// that is only mentioned and not called is no assertion, and neither is a
/// call of a function whose own body asserts but whose name matches no
/// pattern.
///
/// Each violation covers the name of the test function in the call.
final class TestRequiresAssertion extends Rule {
  /// Creates the rule.
  const TestRequiresAssertion();

  /// The rule parameter that names the functions whose call declares a test.
  static const testFunctions = StringListRuleParameter(
    name: 'test_functions',
    defaultValue: ['test', 'testWidgets'],
    description:
        'The names of the functions whose call declares a test. A name is '
        'matched as it is written, without a wildcard.',
  );

  /// The rule parameter that names what counts as an assertion.
  static const assertionPatterns = StringListRuleParameter(
    name: 'assertion_patterns',
    defaultValue: ['expect*', 'verify*', 'assert*', 'fail'],
    description:
        'The names whose call in the body of a test counts as an assertion. '
        'A * stands for any run of characters, also for none. The leading '
        'underscores of a called name are left out.',
  );

  @override
  String get name => 'test_requires_assertion';

  @override
  Tier get tier => Tier.blocking;

  @override
  RuleScope get scope => RuleScope.dart;

  @override
  String get message =>
      'This test makes no assertion, so it passes as long as nothing in it '
      'throws.';

  @override
  String get howToFix =>
      "Assert on what the code under test returns or does, with 'expect' or "
      "another call that 'assertion_patterns' names; delete a test that has "
      'nothing to check.';

  @override
  RuleParameterSchema get parameterSchema =>
      const RuleParameterSchema([testFunctions, assertionPatterns]);

  @override
  List<Violation> violationsIn(ResolvedUnit unit, RuleParameters parameters) {
    final names = <SimpleIdentifier>[];
    unit.unit.accept(
      _AssertionlessTestCollector(
        names,
        testFunctions: {
          for (final name in parameters.valueOf(testFunctions)) name.trim(),
        },
        assertions: _AssertionNames(parameters.valueOf(assertionPatterns)),
      ),
    );
    return [for (final name in names) violationAt(unit, name)];
  }
}

/// Collects, in source order, the name of the test function of every test
/// whose body makes no assertion.
final class _AssertionlessTestCollector extends RecursiveAstVisitor<void> {
  _AssertionlessTestCollector(
    this._names, {
    required this.testFunctions,
    required this.assertions,
  });

  final List<SimpleIdentifier> _names;

  /// The names of the functions whose call declares a test.
  final Set<String> testFunctions;

  /// What counts as an assertion.
  final _AssertionNames assertions;

  @override
  void visitMethodInvocation(MethodInvocation node) {
    if (node.realTarget == null) _judge(node.methodName, node.argumentList);
    super.visitMethodInvocation(node);
  }

  @override
  void visitFunctionExpressionInvocation(FunctionExpressionInvocation node) {
    // A call of a variable that holds a function is resolved to this node.
    final function = node.function.unParenthesized;
    if (function is SimpleIdentifier) _judge(function, node.argumentList);
    super.visitFunctionExpressionInvocation(node);
  }

  /// Adds [name] when the call of it with [arguments] is a test whose body
  /// makes no assertion.
  void _judge(SimpleIdentifier name, ArgumentList arguments) {
    if (!testFunctions.contains(name.name)) return;
    final body = [
      for (final argument in arguments.arguments) ?_functionLiteralIn(argument),
    ];
    if (body.isEmpty) return;
    final finder = _AssertionFinder(assertions);
    for (final function in body) {
      function.accept(finder);
    }
    if (!finder.found) _names.add(name);
  }

  /// The function literal that [argument] is, or `null` when it is anything
  /// else.
  static FunctionExpression? _functionLiteralIn(Argument argument) {
    final function = argument.argumentExpression.unParenthesized;
    return function is FunctionExpression ? function : null;
  }
}

/// Finds out whether the body of a test holds an assertion.
final class _AssertionFinder extends RecursiveAstVisitor<void> {
  _AssertionFinder(this._assertions);

  final _AssertionNames _assertions;

  /// Whether a call of a name that counts as an assertion was found.
  bool found = false;

  @override
  void visitMethodInvocation(MethodInvocation node) {
    if (_assertions.has(node.methodName.name)) found = true;
    super.visitMethodInvocation(node);
  }

  @override
  void visitFunctionExpressionInvocation(FunctionExpressionInvocation node) {
    final name = switch (node.function.unParenthesized) {
      SimpleIdentifier(:final name) => name,
      PrefixedIdentifier(:final identifier) => identifier.name,
      PropertyAccess(:final propertyName) => propertyName.name,
      _ => null,
    };
    if (name != null && _assertions.has(name)) found = true;
    super.visitFunctionExpressionInvocation(node);
  }

  @override
  void visitAssertStatement(AssertStatement node) {
    if (_assertions.has(node.assertKeyword.lexeme)) found = true;
    super.visitAssertStatement(node);
  }
}

/// Tells the names that count as an assertion from all others.
final class _AssertionNames {
  /// Creates the test for the names that match one of [patterns]. A pattern
  /// that is empty is left out.
  _AssertionNames(List<String> patterns) : _name = _expressionOf(patterns);

  /// Matches a whole name that one of the patterns stands for, or `null`
  /// when there is no pattern.
  final RegExp? _name;

  /// Whether [name] counts as an assertion: as it is written, or without
  /// its leading underscores, so that a private helper counts like a public
  /// one of the same name.
  bool has(String name) {
    final pattern = _name;
    if (pattern == null) return false;
    return pattern.hasMatch(name) ||
        pattern.hasMatch(name.replaceFirst(_leadingUnderscores, ''));
  }

  static final _leadingUnderscores = RegExp('^_+');

  static RegExp? _expressionOf(List<String> patterns) {
    final alternatives = [
      for (final pattern in patterns)
        if (pattern.trim().isNotEmpty)
          pattern.trim().split('*').map(RegExp.escape).join('.*'),
    ];
    if (alternatives.isEmpty) return null;
    return RegExp('^(?:${alternatives.join('|')})\$');
  }
}
