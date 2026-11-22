import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/token.dart';
import 'package:analyzer/dart/ast/visitor.dart';
import 'package:analyzer/dart/element/element.dart';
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
/// by the object. The helpers of another file are not looked into; a call of
/// one is an assertion by its name alone.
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
    unit.unit.accept(
      _AssertionlessTestCollector(
        names,
        testFunctions: {
          for (final name in parameters.valueOf(testFunctions)) name.trim(),
        },
        assertions: _AssertionReach(
          _Helpers.of(unit.unit),
          _AssertionNames(parameters.valueOf(assertionPatterns)),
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
    required this.assertions,
  });

  final List<SimpleIdentifier> _names;

  /// The names of the functions whose call declares a test.
  final Set<String> testFunctions;

  /// Which code makes an assertion.
  final _AssertionReach assertions;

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
    if (!assertions.isReachedFrom(body)) _names.add(name);
  }

  /// The function literal that [argument] is, or `null` when it is anything
  /// else.
  static FunctionExpression? _functionLiteralIn(Argument argument) {
    final function = argument.argumentExpression.unParenthesized;
    return function is FunctionExpression ? function : null;
  }
}

/// Decides whether code makes an assertion, itself or through the helpers of
/// its file.
final class _AssertionReach {
  _AssertionReach(this._helpers, this._assertions);

  final _Helpers _helpers;
  final _AssertionNames _assertions;

  /// What each piece of code that was looked into holds. A helper is read
  /// once, however many tests name it.
  final Map<AstNode, _CodeSummary> _summaries = {};

  /// Whether one of [code], or a helper that can be reached from it through
  /// any number of helpers, holds an assertion.
  ///
  /// Every piece of code is looked into once for one question, so helpers
  /// that name each other in a circle end the search like any others.
  bool isReachedFrom(Iterable<AstNode> code) {
    final seen = <AstNode>{};
    final open = [...code];
    while (open.isNotEmpty) {
      final next = open.removeLast();
      if (!seen.add(next)) continue;
      final summary = _summaries[next] ??= _summaryOf(next);
      if (summary.asserts) return true;
      open.addAll(summary.helpers);
    }
    return false;
  }

  _CodeSummary _summaryOf(AstNode code) {
    final reader = _CodeReader(_helpers, _assertions);
    code.accept(reader);
    return (asserts: reader.asserts, helpers: reader.helpers);
  }
}

/// What one piece of code holds: whether a call in it counts as an assertion
/// by its name, and the helpers of the file it names.
typedef _CodeSummary = ({bool asserts, Set<AstNode> helpers});

/// Reads one piece of code, at any depth, for its [_CodeSummary].
final class _CodeReader extends RecursiveAstVisitor<void> {
  _CodeReader(this._helpers, this._assertions);

  final _Helpers _helpers;
  final _AssertionNames _assertions;

  /// Whether a call of a name that counts as an assertion was found.
  bool asserts = false;

  /// The code of every helper of the file that a name stands for.
  final Set<AstNode> helpers = {};

  @override
  void visitMethodInvocation(MethodInvocation node) {
    if (_assertions.has(node.methodName.name)) asserts = true;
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
    if (name != null && _assertions.has(name)) asserts = true;
    super.visitFunctionExpressionInvocation(node);
  }

  @override
  void visitAssertStatement(AssertStatement node) {
    if (_assertions.has(node.assertKeyword.lexeme)) asserts = true;
    super.visitAssertStatement(node);
  }

  @override
  void visitSimpleIdentifier(SimpleIdentifier node) {
    helpers.addAll(_helpers.namedBy(node));
  }
}

/// The helpers of one file: the functions, the methods and the variables
/// with an initializer that the compilation unit declares, each with the
/// code a use of it can run.
final class _Helpers {
  _Helpers._();

  /// Reads the helpers that [unit] declares, at any depth.
  factory _Helpers.of(CompilationUnit unit) {
    final helpers = _Helpers._();
    unit.accept(_HelperCollector(helpers));
    return helpers;
  }

  /// The code of each helper that a name resolves to by itself: a function,
  /// top-level or local, a static method, and a variable that is no instance
  /// field.
  final Map<Element, AstNode> _resolved = {};

  /// The code of the instance members, by name: which of those of one name
  /// runs is decided by the object.
  final Map<String, List<AstNode>> _instanceMembers = {};

  /// The code of every helper that [name] can stand for; empty when it
  /// stands for nothing the file declares.
  Iterable<AstNode> namedBy(SimpleIdentifier name) {
    final element = name.element?.baseElement;
    if (element == null || _isInstanceMember(element)) {
      return _instanceMembers[name.name] ?? const [];
    }
    final variable = element is PropertyAccessorElement
        ? element.variable
        : null;
    return [?_resolved[element] ?? _resolved[variable]];
  }

  /// Whether [element] is a member that an object has: a method, a getter, a
  /// setter or a field of a type or an extension that is not static.
  static bool _isInstanceMember(Element element) => switch (element) {
    MethodElement(:final isStatic) ||
    FieldElement(:final isStatic) => !isStatic,
    PropertyAccessorElement(:final isStatic, :final enclosingElement) =>
      enclosingElement is InstanceElement && !isStatic,
    _ => false,
  };
}

/// Collects the helpers that a compilation unit declares.
final class _HelperCollector extends RecursiveAstVisitor<void> {
  _HelperCollector(this._helpers);

  final _Helpers _helpers;

  @override
  void visitFunctionDeclaration(FunctionDeclaration node) {
    _add(node.declaredFragment?.element, node.name, node.functionExpression);
    super.visitFunctionDeclaration(node);
  }

  @override
  void visitMethodDeclaration(MethodDeclaration node) {
    _add(node.declaredFragment?.element, node.name, node);
    super.visitMethodDeclaration(node);
  }

  @override
  void visitVariableDeclaration(VariableDeclaration node) {
    final initializer = node.initializer;
    if (initializer != null) {
      _add(node.declaredFragment?.element, node.name, initializer);
    }
    super.visitVariableDeclaration(node);
  }

  /// Adds [code] as what a use of the helper [element], declared under
  /// [name], can run.
  void _add(Element? element, Token name, AstNode code) {
    if (element == null) return;
    if (_Helpers._isInstanceMember(element)) {
      (_helpers._instanceMembers[name.lexeme] ??= []).add(code);
    } else {
      _helpers._resolved[element] = code;
    }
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
