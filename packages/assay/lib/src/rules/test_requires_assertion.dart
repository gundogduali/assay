import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/visitor.dart';
import 'package:assay/src/rule_core/resolved_unit.dart';
import 'package:assay/src/rule_core/rule.dart';
import 'package:assay/src/rule_core/rule_parameters.dart';
import 'package:assay/src/rule_core/tier.dart';
import 'package:assay/src/rule_core/violation.dart';
import 'package:assay/src/rules/assertion_reach.dart';
import 'package:assay/src/rules/file_helpers.dart';
import 'package:assay/src/rules/test_side.dart';

/// Reports each test whose body makes no assertion.
///
/// A test is a call of one of the [testFunctions] by its bare name, with at
/// least one function literal among its arguments: `test('adds', () { … })`.
/// The function literals are the body of the test. A call that hands its
/// body over by name, or a call of a method of that name on an object, is not
/// taken for a test. Neither is a call of that name which resolves to
/// something else than a test function: only a function or a variable at
/// the top level of a library counts, and only when the library is a test
/// framework's or on the test side, as [TestSide] says. A method of the
/// class the call stands in, a parameter, a local function, and a function
/// of code that has nothing to do with tests are named alike and no more.
///
/// The body makes an assertion when it holds, at any depth, a call whose name
/// matches one of the [assertionPatterns]: in a loop, in a callback, in a
/// local function. The name of a call is the name directly before its
/// argument list, whatever stands before that name, and it is matched as it
/// is written and without its leading underscores: `_expectSilent` matches
/// `expect*`. An `assert` statement is a call of the name `assert`. A name
/// that a pattern matches and that is only mentioned, not called, is no
/// assertion.
///
/// The body also makes an assertion when it names a helper of the same file
/// that makes one, whatever the helper is called. A helper is a function, a
/// method or a variable with an initializer that the compilation unit
/// declares, and it makes an assertion when its own body or initializer does,
/// by the same reading: through a call that a pattern matches, or through a
/// further helper, however many of them stand between. A helper that is
/// handed on without being called counts like one that is called, since
/// whoever takes it calls it.
///
/// A name stands for the one declaration it resolves to where that is a
/// function, a static method or a variable that is no instance field. A name
/// of an instance member, and a name that does not resolve, stands for every
/// instance member of that name in the file: which of them runs is decided
/// by the object.
///
/// The helpers of another file are not looked into. A function or a method
/// that another file of the test side declares counts as an assertion where
/// the body calls it or hands it on, whatever it is called: no name tells
/// what the helper of a project does. The test side is what [TestSide] says:
/// the libraries in a test directory and those that can see a test
/// framework. A call into any other code, the code under test, the SDK, a
/// package, a test framework itself, is an assertion by its name alone.
///
/// The body makes an assertion, too, when it reads a function value that the
/// file cannot read, by calling it or by handing it on: a parameter of a
/// function around the test, as the body that a wrapper of a test is given;
/// a variable, a field or a getter of a function type that the file gives
/// no value once and for all; a function taken out of a collection. What
/// such a value does is not known, and the rule reports a test only when
/// nothing in its body could reach an assertion.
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
    defaultValue: ['expect*', 'verify*', 'assert*', 'check*', 'fail'],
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
    final testSide = TestSide(unit.unit.declaredFragment);
    unit.unit.accept(
      _AssertionlessTestCollector(
        names,
        testFunctions: {
          for (final name in parameters.valueOf(testFunctions)) name.trim(),
        },
        testSide: testSide,
        assertions: AssertionReach(
          FileHelpers.of(unit.unit),
          AssertionNames(parameters.valueOf(assertionPatterns)),
          testSide,
        ),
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
    required this.testSide,
    required this.assertions,
  });

  final List<SimpleIdentifier> _names;

  /// The names of the functions whose call declares a test.
  final Set<String> testFunctions;

  /// Which of the declarations of those names can declare a test.
  final TestSide testSide;

  /// Which code makes an assertion.
  final AssertionReach assertions;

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
    if (!testFunctions.contains(name.name) ||
        !testSide.declaresTestsWith(name.element?.baseElement)) {
      return;
    }
    final body = [
      for (final argument in arguments.arguments) ?_functionLiteralIn(argument),
    ];
    if (body.isEmpty) return;
    if (!assertions.isReachedFrom(body)) _names.add(name);
  }

  /// The function literal that [argument] is, or `null` when it is anything
  /// else.
  static FunctionExpression? _functionLiteralIn(Argument argument) {
    final function = argument.argumentExpression.unParenthesized;
    return function is FunctionExpression ? function : null;
  }
}
