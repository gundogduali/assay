import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/visitor.dart';
import 'package:assay/src/configuration/configuration.dart';
import 'package:assay/src/rule_core/resolved_unit.dart';
import 'package:assay/src/rule_core/rule.dart';
import 'package:assay/src/rule_core/rule_parameters.dart';
import 'package:assay/src/rule_core/tier.dart';
import 'package:assay/src/rule_core/violation.dart';
import 'package:assay/src/rules/test_calls.dart';
import 'package:assay/src/rules/test_side.dart';

/// Reports a file of tests that the test runner never runs: it lies in a
/// directory of tests, its `main` declares tests, and its name does not end
/// in `_test.dart`.
///
/// The directories of tests are `test` and `integration_test`, whose files
/// ending in `_test.dart` the runners of Dart and of Flutter collect. A
/// file lies in one when a directory of its address is named like one, and
/// its address is no `package:` address: a library below `lib` is not in
/// one, whatever the directories above the package are called.
///
/// The `main` of the file is a function at its top level, and it declares
/// tests when its body holds, at any depth, a call that declares a test or
/// a group, as [TestCalls] reads it, with a function literal among its
/// arguments. A `main` that only hands on the `main` of other files, as a
/// file that gathers tests does, or that starts a program, as a fixture or
/// a tool beside the tests does, is not reported.
///
/// A violation covers the name of `main`.
final class TestFileNotCollected extends Rule {
  /// Creates the rule.
  const TestFileNotCollected();

  @override
  String get name => 'test_file_not_collected';

  @override
  Tier get tier => Tier.blocking;

  @override
  RuleScope get scope => RuleScope.dart;

  @override
  Preset get lowestPreset => Preset.recommended;

  @override
  String get message =>
      "This file declares tests, but its name does not end in '_test.dart', "
      'so the test runner never runs them.';

  @override
  String get howToFix =>
      "Rename the file so that its name ends in '_test.dart'.";

  @override
  RuleParameterSchema get parameterSchema => const RuleParameterSchema([
    TestCalls.testFunctions,
    TestCalls.groupFunctions,
  ]);

  @override
  List<Violation> violationsIn(ResolvedUnit unit, RuleParameters parameters) {
    final directories = Uri.file(unit.path).pathSegments;
    if ((directories.lastOrNull ?? '').endsWith(_collectedEnding) ||
        unit.libraryElement.uri.isScheme(_packageScheme) ||
        !directories.any(_testDirectories.contains)) {
      return const [];
    }
    final calls = TestCalls(TestSide(unit.unit.declaredFragment), parameters);
    return [
      for (final declaration in unit.unit.declarations)
        if (declaration is FunctionDeclaration &&
            declaration.name.lexeme == _main &&
            _declaresTests(declaration, calls))
          violationAt(unit, declaration.name),
    ];
  }

  /// Whether the body of [main] holds a call that declares a test or a
  /// group with a function literal among its arguments.
  static bool _declaresTests(FunctionDeclaration main, TestCalls calls) {
    final finder = _DeclarationFinder(calls);
    main.functionExpression.body.accept(finder);
    return finder.found;
  }

  static const _main = 'main';
  static const _collectedEnding = '_test.dart';
  static const _packageScheme = 'package';

  /// The directories whose files ending in `_test.dart` a runner collects.
  static const _testDirectories = {'test', 'integration_test'};
}

/// Finds a call that declares a test or a group with a body written in
/// place.
final class _DeclarationFinder extends RecursiveAstVisitor<void> {
  _DeclarationFinder(this._calls);

  final TestCalls _calls;

  /// Whether such a call was found.
  bool found = false;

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
    if (_calls.callAt(node)?.functionLiterals.isNotEmpty ?? false) {
      found = true;
    }
  }
}
