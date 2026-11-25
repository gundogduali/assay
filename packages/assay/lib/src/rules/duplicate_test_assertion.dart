import 'package:analysis_server_plugin/edit/change_builder/change_builder.dart';
import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/visitor.dart';
import 'package:analyzer/dart/element/element.dart';
import 'package:analyzer/source/source_range.dart';
import 'package:assay/src/rule_core/resolved_unit.dart';
import 'package:assay/src/rule_core/rule.dart';
import 'package:assay/src/rule_core/rule_fix.dart';
import 'package:assay/src/rule_core/rule_parameters.dart';
import 'package:assay/src/rule_core/tier.dart';
import 'package:assay/src/rule_core/violation.dart';
import 'package:assay/src/rules/repeatable.dart';
import 'package:assay/src/rules/same_code.dart';
import 'package:assay/src/rules/test_side.dart';

/// Reports each assertion that repeats an earlier one of the same block
/// with nothing but assertions between: the second checks what the first
/// has checked.
///
/// An assertion is a statement that is a call of the `expect` of a test
/// framework by its bare name; `expectLater`, which waits, is not one. The
/// two are the same code, as `no_equal_branches` compares branches, and
/// every assertion from the first to the second, the two included, only
/// reads:
///
/// - its value to check, and each named argument, is a literal, a
///   constant, a local variable, a parameter, a field or a top-level
///   variable, a chain of them, a member of the core library that only
///   reads, such as `length`, an index into a list or a map of the core
///   library, or the core operators on them. A getter written in the source
///   and a call can give another value the second time, or change what the
///   next assertion reads, as `iterator.moveNext()` does;
/// - its matcher is such a value too, or a matcher of the test framework
///   made of such values, as `equals(2)` or `hasLength(n)` are. A matcher
///   that runs code or waits, of a function that throws or of a stream or
///   a future, is not: `throwsA`, `emits`, `completion` and their kin.
///
/// A violation covers the statement that repeats. Its fix deletes it,
/// where no comment stands before it.
final class DuplicateTestAssertion extends Rule {
  /// Creates the rule.
  const DuplicateTestAssertion();

  @override
  String get name => 'duplicate_test_assertion';

  @override
  Tier get tier => Tier.advisory;

  @override
  RuleScope get scope => RuleScope.dart;

  @override
  String get message =>
      'This assertion repeats an earlier one of the same block, with only '
      'assertions between, so it checks nothing new.';

  @override
  String get howToFix =>
      'Delete the repeat, or assert what the second check was meant to '
      'check.';

  @override
  RuleFix get fix => const RuleFix(
    description: 'Delete the repeated assertion',
    write: _deleteStatement,
    isAvailableAt: _hasNoComment,
  );

  @override
  List<Violation> violationsIn(ResolvedUnit unit, RuleParameters parameters) {
    final statements = <ExpressionStatement>[];
    unit.unit.accept(_RepeatedAssertionCollector(statements));
    statements.sort((a, b) => a.offset.compareTo(b.offset));
    return [for (final statement in statements) violationAt(unit, statement)];
  }
}

/// Collects each assertion statement that repeats an earlier one of its
/// block with only reading assertions between.
final class _RepeatedAssertionCollector extends RecursiveAstVisitor<void> {
  _RepeatedAssertionCollector(this._statements);

  final List<ExpressionStatement> _statements;

  @override
  void visitBlock(Block node) {
    // The reading assertions since the last statement that is none.
    final run = <ExpressionStatement>[];
    for (final statement in node.statements) {
      if (statement is! ExpressionStatement ||
          !_isReadingAssertion(statement.expression)) {
        run.clear();
        continue;
      }
      if (run.any((earlier) => sameCode(earlier, statement))) {
        _statements.add(statement);
      }
      run.add(statement);
    }
    super.visitBlock(node);
  }

  /// Whether [expression] is a call of a test framework's `expect` whose
  /// arguments only read.
  static bool _isReadingAssertion(Expression expression) {
    if (expression is! MethodInvocation ||
        expression.realTarget != null ||
        expression.methodName.name != _expect ||
        !_isOfFramework(expression.methodName.element)) {
      return false;
    }
    final arguments = expression.argumentList.arguments;
    final positional = [
      for (final argument in arguments)
        if (argument is! NamedArgument) argument.argumentExpression,
    ];
    if (positional.length != 2) return false;
    return _reads(positional.first) &&
        _isReadingMatcher(positional.last) &&
        arguments.whereType<NamedArgument>().every(
          (argument) => _reads(argument.argumentExpression),
        );
  }

  /// Whether [expression] only reads, and gives the same value while
  /// nothing writes what it reads.
  static bool _reads(Expression expression) {
    final plain = expression.unParenthesized;
    return isRepeatable(plain) || _readsName(plain) || _readsThrough(plain);
  }

  /// Whether [plain] is a name, or a chain of names, whose every part reads
  /// what is stored.
  static bool _readsName(Expression plain) => switch (plain) {
    SimpleIdentifier(:final element) => _isStoredValue(element),
    PrefixedIdentifier(:final prefix, :final identifier) =>
      (prefix.element is PrefixElement || _reads(prefix)) &&
          _isStoredValue(identifier.element),
    PropertyAccess(:final target?, :final propertyName, isCascaded: false) =>
      _reads(target) && _isStoredValue(propertyName.element),
    _ => false,
  };

  /// Whether [plain] is an index, a `!` or an operator of the core library
  /// on values that only read.
  static bool _readsThrough(Expression plain) => switch (plain) {
    IndexExpression(:final target?, :final index, isCascaded: false) =>
      _isCoreMember(plain.element) && _reads(target) && _reads(index),
    PostfixExpression(:final operand) when plain.operator.lexeme == '!' =>
      _reads(operand),
    BinaryExpression(:final leftOperand, :final rightOperand) =>
      _isCoreMember(plain.element) &&
          _reads(leftOperand) &&
          _reads(rightOperand),
    _ => false,
  };

  /// Whether reading [element] gives what is stored: a variable, a field
  /// whose getter no source declares, or a member of the core library that
  /// only reads.
  static bool _isStoredValue(Element? element) => switch (element) {
    LocalVariableElement() || FormalParameterElement() => true,
    GetterElement(:final isOriginVariable) =>
      isOriginVariable ||
          (_readingCoreMembers.contains(element.name) &&
              _isCoreMember(element)),
    _ => false,
  };

  static bool _isCoreMember(Element? element) =>
      element?.library?.isDartCore ?? false;

  /// Whether [matcher] only reads: a value that does, or a matcher of a
  /// test framework that runs no code and waits for nothing, made of such
  /// values.
  static bool _isReadingMatcher(Expression matcher) {
    final plain = matcher.unParenthesized;
    final name = switch (plain) {
      SimpleIdentifier(:final name) => name,
      MethodInvocation(realTarget: null, :final methodName) => methodName.name,
      _ => null,
    };
    if (name != null && _runsOrWaits.any(name.startsWith)) return false;
    if (plain is! MethodInvocation) return _reads(plain);
    return plain.realTarget == null &&
        _isOfFramework(plain.methodName.element) &&
        plain.argumentList.arguments.every(
          (argument) => _reads(argument.argumentExpression),
        );
  }

  static bool _isOfFramework(Element? element) {
    final library = element?.library;
    return library != null &&
        (TestSide.isOfFramework(library) || _isStandIn(element));
  }

  /// Whether [element] is a function at the top level of a library on the
  /// test side that is no framework's: a stand-in for one, as the tests of
  /// a framework's users write them.
  static bool _isStandIn(Element? element) =>
      element is TopLevelFunctionElement &&
      !element.library.uri.isScheme('package');

  static const _expect = 'expect';

  /// The beginnings of the names of the matchers that run code or wait.
  static const _runsOrWaits = [
    'throws',
    'emits',
    'neverEmits',
    'mayEmit',
    'completion',
    'completes',
    'prints',
    'doesNotComplete',
  ];

  /// The members of the core library that only read the object they are
  /// called on.
  static const _readingCoreMembers = {
    'length',
    'isEmpty',
    'isNotEmpty',
    'first',
    'last',
    'single',
    'keys',
    'values',
  };
}

/// The statement of the violation at [site], or `null` where there is none.
ExpressionStatement? _statementAt(FixSite site) {
  final node = site.unit.unit.nodeCovering(
    offset: site.offset,
    length: site.length,
  );
  return node is ExpressionStatement &&
          node.offset == site.offset &&
          node.parent is Block
      ? node
      : null;
}

/// Whether the statement at [site] has no comment before it, which a
/// deletion would take with it.
bool _hasNoComment(FixSite site) =>
    _statementAt(site)?.beginToken.precedingComments == null;

void _deleteStatement(FixSite site, DartFileEditBuilder builder) {
  final statement = _statementAt(site);
  final before = statement?.beginToken.previous;
  if (statement == null || before == null) return;
  builder.addDeletion(SourceRange(before.end, statement.end - before.end));
}
