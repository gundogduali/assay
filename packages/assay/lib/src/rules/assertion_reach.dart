import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/visitor.dart';
import 'package:analyzer/dart/element/element.dart';
import 'package:analyzer/dart/element/type.dart';
import 'package:assay/src/rules/file_helpers.dart';
import 'package:assay/src/rules/test_side.dart';

/// Decides whether code makes an assertion, itself or through the helpers of
/// its file.
final class AssertionReach {
  /// Creates the reach of the assertions named by [_assertions] in a file
  /// whose helpers are [_helpers] and that sees the test side as [_testSide]
  /// says.
  AssertionReach(this._helpers, this._assertions, this._testSide);

  final FileHelpers _helpers;
  final AssertionNames _assertions;
  final TestSide _testSide;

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
    final reader = _CodeReader(this, _parametersOf(code));
    code.accept(reader);
    return (asserts: reader.asserts, helpers: reader.helpers);
  }

  /// The parameters that [code] declares for itself, when it is a function
  /// or a method.
  static Set<Element> _parametersOf(AstNode code) {
    final list = switch (code) {
      FunctionExpression(:final parameters) ||
      MethodDeclaration(:final parameters) => parameters,
      _ => null,
    };
    return {
      for (final parameter in list?.parameters ?? const <FormalParameter>[])
        ?parameter.declaredFragment?.element,
    };
  }
}

/// What one piece of code holds: whether something in it counts as an
/// assertion, and the helpers of the file it names.
typedef _CodeSummary = ({bool asserts, Set<AstNode> helpers});

/// Reads one piece of code, at any depth, for its [_CodeSummary].
///
/// Four things in it count as an assertion: a call of a name that the
/// assertion patterns match; a function or a method that another file of
/// the test side declares, called or handed on, since no name tells what a
/// helper of a project does; a function value that the file cannot read;
/// and a function taken out of a collection by an index.
///
/// A function value is what a name of a function type stands for where it
/// is read, called or handed on: a parameter, a variable, a field or a
/// getter. The file can read it when the name is a parameter of the code
/// that is read, which gets its value from the code that named it, or when
/// the file says what the name holds, and then that is read in its place.
/// Any other may hold code that asserts: the body a wrapper of a test is
/// given, a variable that is assigned elsewhere, an entry of a table of
/// cases.
final class _CodeReader extends RecursiveAstVisitor<void> {
  _CodeReader(AssertionReach reach, this._ownParameters)
    : _helpers = reach._helpers,
      _assertions = reach._assertions,
      _testSide = reach._testSide;

  final FileHelpers _helpers;
  final AssertionNames _assertions;
  final TestSide _testSide;

  /// The parameters that the code which is read declares for itself.
  final Set<Element> _ownParameters;

  /// Whether something that counts as an assertion was found.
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
      final SimpleIdentifier name => name,
      PrefixedIdentifier(:final identifier) => identifier,
      PropertyAccess(:final propertyName) => propertyName,
      _ => null,
    };
    if (name != null && _assertions.has(name.name)) asserts = true;
    if (node.element != null) {
      // An object that is called like a function runs its method `call`.
      helpers.addAll(_helpers.instanceMembersNamed(_callMethod));
      if (_testSide.declaresElsewhere(node.element?.baseElement)) {
        asserts = true;
      }
    } else if (name != null && _isUnread(name)) {
      // What is called is a function whatever its type says: `dynamic`.
      asserts = true;
    }
    super.visitFunctionExpressionInvocation(node);
  }

  static const _callMethod = 'call';

  @override
  void visitAssertStatement(AssertStatement node) {
    if (_assertions.has(node.assertKeyword.lexeme)) asserts = true;
    super.visitAssertStatement(node);
  }

  @override
  void visitIndexExpression(IndexExpression node) {
    if (node.inGetterContext() && _isFunction(node.staticType)) asserts = true;
    super.visitIndexExpression(node);
  }

  @override
  void visitSimpleIdentifier(SimpleIdentifier node) {
    helpers.addAll(_helpers.namedBy(node));
    if (_isFunction(node.staticType) && _isUnread(node)) asserts = true;
    if (_testSide.declaresElsewhere(node.element?.baseElement)) asserts = true;
  }

  /// Whether [name] is read here as a parameter, a variable, a field or a
  /// getter whose value the file cannot read.
  bool _isUnread(SimpleIdentifier name) {
    if (!name.inGetterContext()) return false;
    return switch (name.element?.baseElement) {
      final FormalParameterElement parameter => !_ownParameters.contains(
        parameter,
      ),
      final VariableElement variable => !_helpers.saysValueOf(variable),
      final PropertyAccessorElement accessor => !_helpers.saysValueOf(accessor),
      _ => false,
    };
  }

  /// Whether [type] is the type of a function.
  static bool _isFunction(DartType? type) =>
      type is FunctionType || (type?.isDartCoreFunction ?? false);
}

/// Tells the names that count as an assertion from all others.
final class AssertionNames {
  /// Creates the test for the names that match one of [patterns]. A pattern
  /// that is empty is left out.
  AssertionNames(List<String> patterns) : _name = _expressionOf(patterns);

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
