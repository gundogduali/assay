import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/visitor.dart';
import 'package:assay/src/rule_core/resolved_unit.dart';
import 'package:assay/src/rule_core/rule.dart';
import 'package:assay/src/rule_core/rule_parameters.dart';
import 'package:assay/src/rule_core/tier.dart';
import 'package:assay/src/rule_core/violation.dart';
import 'package:assay/src/rules/assertion_reach.dart';
import 'package:assay/src/rules/file_helpers.dart';
import 'package:assay/src/rules/test_calls.dart';
import 'package:assay/src/rules/test_side.dart';

/// Reports each group of tests that declares no test.
///
/// A group is a call of a function that `group_functions` names, read as
/// [TestCalls] reads it, with a function literal among its arguments: its
/// body. The body declares a test when it holds, at any depth, a call of a
/// name that `test_functions` or `group_functions` names; a group inside
/// it counts, and is judged itself.
///
/// What the body cannot be seen to leave without a test counts as one, as
/// `test_requires_assertion` reads a body for an assertion: a helper of the
/// same file that declares a test, however many helpers stand between; a
/// function or a method that another file of the test side declares; and
/// a function value that the file cannot read, such as a parameter of a
/// function around the group or a function taken out of a table of cases.
///
/// A group that is skipped, given a `skip` argument other than the literal
/// `false` or `null`, reports that it is skipped and not a success, and is
/// not reported.
///
/// Each violation covers the name of the group function in the call.
final class EmptyTestGroup extends Rule {
  /// Creates the rule.
  const EmptyTestGroup();

  @override
  String get name => 'empty_test_group';

  @override
  Tier get tier => Tier.advisory;

  @override
  RuleScope get scope => RuleScope.dart;

  @override
  String get message =>
      'This group declares no test, so it reports success while it checks '
      'nothing.';

  @override
  String get howToFix =>
      'Add the tests the group was meant to hold, or delete the group.';

  @override
  RuleParameterSchema get parameterSchema => const RuleParameterSchema([
    TestCalls.testFunctions,
    TestCalls.groupFunctions,
  ]);

  @override
  List<Violation> violationsIn(ResolvedUnit unit, RuleParameters parameters) {
    final testSide = TestSide(unit.unit.declaredFragment);
    final calls = TestCalls(testSide, parameters);
    final reach = AssertionReach(
      FileHelpers.of(unit.unit),
      AssertionNames([...calls.testNames, ...calls.groupNames]),
      testSide,
    );
    final names = <SimpleIdentifier>[];
    unit.unit.accept(_EmptyGroupCollector(calls, reach, names));
    return [for (final name in names) violationAt(unit, name)];
  }
}

/// Collects, in source order, the name of the group function of each group
/// whose body declares no test.
final class _EmptyGroupCollector extends RecursiveAstVisitor<void> {
  _EmptyGroupCollector(this._calls, this._declarations, this._names);

  final TestCalls _calls;

  /// Which code declares a test, read as code that makes an assertion is
  /// read, with the names of the test and group functions for the
  /// assertions.
  final AssertionReach _declarations;

  final List<SimpleIdentifier> _names;

  @override
  void visitMethodInvocation(MethodInvocation node) {
    _judge(node);
    super.visitMethodInvocation(node);
  }

  @override
  void visitFunctionExpressionInvocation(FunctionExpressionInvocation node) {
    _judge(node);
    super.visitFunctionExpressionInvocation(node);
  }

  void _judge(Expression node) {
    final call = _calls.callAt(node);
    if (call == null || !call.isGroup || _isSkipped(call)) return;
    final body = call.functionLiterals;
    if (body.isNotEmpty && !_declarations.isReachedFrom(body)) {
      _names.add(call.name);
    }
  }

  /// Whether [call] is given a `skip` argument that may skip the group.
  static bool _isSkipped(TestCall call) => call.arguments.arguments.any(
    (argument) =>
        argument is NamedArgument &&
        argument.name.lexeme == _skip &&
        switch (argument.argumentExpression.unParenthesized) {
          BooleanLiteral(value: false) || NullLiteral() => false,
          _ => true,
        },
  );

  static const _skip = 'skip';
}
