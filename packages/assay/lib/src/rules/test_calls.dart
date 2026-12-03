import 'dart:collection';

import 'package:analyzer/dart/ast/ast.dart';
import 'package:assay/src/rule_core/rule_parameters.dart';
import 'package:assay/src/rules/test_side.dart';

/// What declares a test or a group of tests, as the rules on the structure
/// of tests see it.
///
/// A declaration is a call of one of the functions that [testFunctions] or
/// [groupFunctions] names, by its bare name, that resolves to a function or
/// a variable at the top level of a library of a test framework or of the
/// test side, as [TestSide.declaresTestsWith] says. A method of that name,
/// a parameter and a local function are other things, and so is a function
/// of code that has nothing to do with tests.
final class TestCalls {
  /// Creates the reading of the calls of a file that sees the test side as
  /// [_testSide] says, under the rule parameters [parameters].
  TestCalls(this._testSide, RuleParameters parameters)
    : _tests = _namesIn(parameters.valueOf(testFunctions)),
      _groups = _namesIn(parameters.valueOf(groupFunctions));

  /// The rule parameter that names the functions whose call declares a test.
  static const testFunctions = StringListRuleParameter(
    name: 'test_functions',
    defaultValue: ['test', 'testWidgets', 'blocTest'],
    description:
        'The names of the functions whose call declares a test. A name is '
        'matched as it is written, without a wildcard.',
  );

  /// The rule parameter that names the functions whose call declares a
  /// group of tests.
  static const groupFunctions = StringListRuleParameter(
    name: 'group_functions',
    defaultValue: ['group'],
    description:
        'The names of the functions whose call declares a group of tests. A '
        'name is matched as it is written, without a wildcard.',
  );

  final TestSide _testSide;
  final Set<String> _tests;
  final Set<String> _groups;

  /// The names of the functions whose call declares a test, as a view that
  /// refuses changes.
  Set<String> get testNames => UnmodifiableSetView(_tests);

  /// The names of the functions whose call declares a group, as a view that
  /// refuses changes.
  Set<String> get groupNames => UnmodifiableSetView(_groups);

  /// The declaration that [node] makes, or `null` where it makes none.
  TestCall? callAt(AstNode node) {
    final (name, arguments) = switch (node) {
      MethodInvocation(
        realTarget: null,
        :final methodName,
        :final argumentList,
      ) =>
        (methodName, argumentList),
      FunctionExpressionInvocation(
        :final SimpleIdentifier function,
        :final argumentList,
      ) =>
        (function, argumentList),
      _ => (null, null),
    };
    if (name == null || arguments == null) return null;
    final isTest = _tests.contains(name.name);
    if (!isTest && !_groups.contains(name.name)) return null;
    if (!_testSide.declaresTestsWith(name.element?.baseElement)) return null;
    return TestCall._(name, arguments, isGroup: !isTest);
  }

  static Set<String> _namesIn(List<String> names) => {
    for (final name in names)
      if (name.trim().isNotEmpty) name.trim(),
  };
}

/// One call that declares a test or a group of tests.
final class TestCall {
  const TestCall._(this.name, this.arguments, {required this.isGroup});

  /// The name of the function called.
  final SimpleIdentifier name;

  /// The arguments of the call.
  final ArgumentList arguments;

  /// Whether the call declares a group rather than a test.
  final bool isGroup;

  /// The first positional argument, which names the test or the group, or
  /// `null` where there is none.
  Expression? get description {
    for (final argument in arguments.arguments) {
      if (argument is! NamedArgument) {
        return argument.argumentExpression.unParenthesized;
      }
    }
    return null;
  }

  /// The text of [description] where it is a string literal without
  /// interpolation, or `null` where it is anything else.
  String? get literalDescription => switch (description) {
    final StringLiteral literal => literal.stringValue,
    _ => null,
  };

  /// The function literals among the arguments: the body of the test or the
  /// group, and the callbacks it is given by name.
  List<FunctionExpression> get functionLiterals => [
    for (final argument in arguments.arguments)
      if (argument.argumentExpression.unParenthesized
          case final FunctionExpression function)
        function,
  ];
}
