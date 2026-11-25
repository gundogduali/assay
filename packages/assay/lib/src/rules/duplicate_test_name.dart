import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/visitor.dart';
import 'package:assay/src/rule_core/resolved_unit.dart';
import 'package:assay/src/rule_core/rule.dart';
import 'package:assay/src/rule_core/rule_parameters.dart';
import 'package:assay/src/rule_core/tier.dart';
import 'package:assay/src/rule_core/violation.dart';
import 'package:assay/src/rules/test_calls.dart';
import 'package:assay/src/rules/test_side.dart';

/// Reports each test whose full name, the names of its groups and its own,
/// is the name of an earlier test.
///
/// A test and a group are declared as [TestCalls] reads them: a call of a
/// function that `test_functions` or `group_functions` names, which
/// resolves to a test framework or to the test side. Its name is its first
/// positional argument, a string literal without interpolation; a name that
/// is computed is not compared.
///
/// Two tests are compared when they stand beside each other: both are
/// statements of their own in the same block, the body of one group, the
/// body of a `main` or any other block. Groups of one name beside each
/// other are read as one group, as the runner names their tests alike: a
/// test of one of them is compared with the tests of the others. A test
/// inside an `if`, a loop or a closure is not beside the others: of two
/// tests of one name in the two branches of an `if`, one runs. Two groups
/// of one name are not reported themselves: the names of their tests can
/// still differ, and a file often splits one subject in several groups.
///
/// `test` and `testWidgets` declare tests alike.
///
/// Each violation covers the name of the test that repeats.
final class DuplicateTestName extends Rule {
  /// Creates the rule.
  const DuplicateTestName();

  @override
  String get name => 'duplicate_test_name';

  @override
  Tier get tier => Tier.advisory;

  @override
  RuleScope get scope => RuleScope.dart;

  @override
  String get message =>
      'This test has the name of an earlier test of the same group, so a '
      'report or a run by name cannot tell the two apart.';

  @override
  String get howToFix =>
      'Give each test a name of its own that says what it checks, or delete '
      'the copy.';

  @override
  RuleParameterSchema get parameterSchema => const RuleParameterSchema([
    TestCalls.testFunctions,
    TestCalls.groupFunctions,
  ]);

  @override
  List<Violation> violationsIn(ResolvedUnit unit, RuleParameters parameters) {
    final names = <Expression>{};
    final calls = TestCalls(TestSide(unit.unit.declaredFragment), parameters);
    unit.unit.accept(_RepeatedNameCollector(calls, names));
    final sorted = names.toList()..sort((a, b) => a.offset.compareTo(b.offset));
    return [for (final name in sorted) violationAt(unit, name)];
  }
}

/// Collects the name of each test that repeats the name of an earlier one
/// beside it.
final class _RepeatedNameCollector extends RecursiveAstVisitor<void> {
  _RepeatedNameCollector(this._calls, this._names);

  final TestCalls _calls;
  final Set<Expression> _names;

  @override
  void visitBlock(Block node) {
    _judgeTests(_declarationsIn(node.statements, isGroup: false));
    final groups = <String, List<TestCall>>{};
    for (final group in _declarationsIn(node.statements, isGroup: true)) {
      (groups[group.literalDescription ?? ''] ??= []).add(group);
    }
    for (final ofOneName in groups.values) {
      if (ofOneName.length > 1) _judgeTests(ofOneName.expand(_testsOf));
    }
    super.visitBlock(node);
  }

  /// Adds the name of each of [tests] that an earlier one of them has.
  void _judgeTests(Iterable<TestCall> tests) {
    final seen = <String>{};
    for (final test in tests) {
      final text = test.literalDescription;
      final description = test.description;
      if (text != null && description != null && !seen.add(text)) {
        _names.add(description);
      }
    }
  }

  /// The tests that stand as statements of their own in the body of
  /// [group].
  Iterable<TestCall> _testsOf(TestCall group) => [
    for (final body in group.functionLiterals)
      ...switch (body.body) {
        BlockFunctionBody(:final block) => _declarationsIn(
          block.statements,
          isGroup: false,
        ),
        ExpressionFunctionBody(:final expression) => [
          ?_declarationAt(expression, isGroup: false),
        ],
        _ => const <TestCall>[],
      },
  ];

  /// The declarations of tests, or of groups where [isGroup], with a
  /// literal name that stand among [statements] as statements of their own.
  List<TestCall> _declarationsIn(
    List<Statement> statements, {
    required bool isGroup,
  }) => [
    for (final statement in statements)
      if (statement is ExpressionStatement)
        ?_declarationAt(statement.expression, isGroup: isGroup),
  ];

  /// The declaration of a test, or of a group where [isGroup], with a
  /// literal name that [expression] makes, or `null` where it makes none.
  TestCall? _declarationAt(Expression expression, {required bool isGroup}) {
    final call = _calls.callAt(expression);
    return call != null &&
            call.isGroup == isGroup &&
            call.literalDescription != null
        ? call
        : null;
  }
}
