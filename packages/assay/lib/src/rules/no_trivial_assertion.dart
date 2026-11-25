import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/syntactic_entity.dart';
import 'package:analyzer/dart/ast/token.dart';
import 'package:analyzer/dart/ast/visitor.dart';
import 'package:analyzer/dart/element/type_system.dart';
import 'package:assay/src/rule_core/resolved_unit.dart';
import 'package:assay/src/rule_core/rule.dart';
import 'package:assay/src/rule_core/rule_parameters.dart';
import 'package:assay/src/rule_core/tier.dart';
import 'package:assay/src/rule_core/violation.dart';
import 'package:assay/src/rules/literal_folding.dart';

/// Reports each assertion that is always true, whatever the code under test
/// does.
///
/// An assertion is a call of `expect` or `expectLater` by its bare name with
/// two positional arguments, or an `assert`, as a statement or in the
/// initializers of a constructor.
///
/// A call of `expect` is always true in three cases. Its two arguments are
/// the same plain operand: `expect(1, 1)`, `expect(total, total)`. Its first
/// argument is a literal and its second the matcher of that literal:
/// `expect(true, isTrue)`, `expect(null, isNull)`, `expect(0, isNotNull)`.
/// Or its first argument always holds and its second stands for `true`:
/// `expect(total == total, isTrue)`. A second argument `equals(x)` is read as
/// `x`.
///
/// An `assert` is always true when its condition always holds: it is the
/// literal `true`, or `==` between two same plain operands.
///
/// Two more shapes are always true, each with a message of its own. A call
/// of `expect` whose matcher is `isNotNull` and whose value has a type that
/// cannot hold null: `expect(cart.total, isNotNull)` for an `int`. And an
/// `assert` whose condition is made of literals only and folds to `true`,
/// see [foldsToTrue]: `assert(2 > 1)`. An `assert(false)`, which marks a
/// place that must not be reached, never holds and is not reported.
///
/// A plain operand is a literal (a number, a string without interpolation,
/// `true`, `false`, `null`) or a chain of names (`total`, `cart.total`,
/// `this.total`). Two plain operands are the same when they are written with
/// the same tokens. A call, an object creation, an index and a collection
/// literal are no plain operands: comparing two of them with each other can
/// be a test of the code that makes them.
///
/// Each violation covers the assertion: the call with its arguments, or the
/// `assert` from its keyword to its closing parenthesis.
final class NoTrivialAssertion extends Rule {
  /// Creates the rule.
  const NoTrivialAssertion();

  @override
  String get name => 'no_trivial_assertion';

  @override
  Tier get tier => Tier.blocking;

  @override
  RuleScope get scope => RuleScope.dart;

  @override
  String get message =>
      'This assertion is always true: it compares a value with itself or '
      'asserts a literal, so it can never fail.';

  @override
  String get howToFix =>
      'Compare a value that the code under test produced with the value you '
      'expect; delete an assertion that has nothing to check.';

  /// The message of a violation at an `expect` of `isNotNull` on a value
  /// whose type cannot hold null.
  static const notNullableMessage =
      'This assertion is always true: the type of the value cannot hold '
      "null, so 'isNotNull' never fails.";

  /// How to fix a violation at an `expect` of `isNotNull` on a value whose
  /// type cannot hold null.
  static const notNullableHowToFix =
      'Assert on what the value holds; delete the assertion where only '
      'making the value is under test.';

  /// The message of a violation at an `assert` of literals only.
  static const literalConditionMessage =
      'This assertion is always true: its condition is made of literals '
      'only, so it holds whatever the code does.';

  /// How to fix a violation at an `assert` of literals only.
  static const literalConditionHowToFix =
      'Assert a condition on the values the code works with, or delete the '
      'assertion.';

  @override
  List<Violation> violationsIn(ResolvedUnit unit, RuleParameters parameters) {
    final places = <_Place>[];
    unit.unit.accept(_TrivialAssertionCollector(places, unit.typeSystem));
    return [
      for (final place in places)
        _withText(violationBetween(unit, place.first, place.last), place.kind),
    ];
  }

  /// [general] with the message and the how-to-fix text of [kind].
  static Violation _withText(Violation general, _Kind kind) {
    final (message, howToFix) = switch (kind) {
      _Kind.general => (general.message, general.howToFix),
      _Kind.notNullable => (notNullableMessage, notNullableHowToFix),
      _Kind.literalCondition => (
        literalConditionMessage,
        literalConditionHowToFix,
      ),
    };
    return Violation(
      rule: general.rule,
      file: general.file,
      range: general.range,
      message: message,
      howToFix: howToFix,
    );
  }
}

/// Which text a violation has.
enum _Kind { general, notNullable, literalCondition }

/// The stretch of source one violation covers, from the start of `first` to
/// the end of `last`, and which text it has.
typedef _Place = ({SyntacticEntity first, SyntacticEntity last, _Kind kind});

/// Collects the place of every assertion that is always true, in source
/// order.
final class _TrivialAssertionCollector extends RecursiveAstVisitor<void> {
  _TrivialAssertionCollector(this._places, this._typeSystem);

  final List<_Place> _places;
  final TypeSystem _typeSystem;

  @override
  void visitMethodInvocation(MethodInvocation node) {
    if (node.realTarget == null &&
        _expectFunctions.contains(node.methodName.name)) {
      if (_isAlwaysTrue(node.argumentList)) {
        _places.add((first: node, last: node, kind: _Kind.general));
      } else if (_checksNotNullOnNonNullable(node.argumentList)) {
        _places.add((first: node, last: node, kind: _Kind.notNullable));
      }
    }
    super.visitMethodInvocation(node);
  }

  /// Whether a call of `expect` with [arguments] checks with `isNotNull` a
  /// value whose type cannot hold null.
  bool _checksNotNullOnNonNullable(ArgumentList arguments) {
    final positional = [
      for (final argument in arguments.arguments)
        if (argument is! NamedArgument)
          argument.argumentExpression.unParenthesized,
    ];
    if (positional case [
      final actual,
      SimpleIdentifier(:final name),
    ] when name == _isNotNull) {
      final type = actual.staticType;
      return type != null && _typeSystem.isNonNullable(type);
    }
    return false;
  }

  @override
  void visitAssertStatement(AssertStatement node) {
    _judgeAssert(node);
    super.visitAssertStatement(node);
  }

  @override
  void visitAssertInitializer(AssertInitializer node) {
    _judgeAssert(node);
    super.visitAssertInitializer(node);
  }

  void _judgeAssert(Assertion node) {
    final condition = node.condition.unParenthesized;
    final kind = _alwaysHolds(condition)
        ? _Kind.general
        : foldsToTrue(condition)
        ? _Kind.literalCondition
        : null;
    if (kind != null) {
      _places.add((
        first: node.assertKeyword,
        last: node.rightParenthesis,
        kind: kind,
      ));
    }
  }

  /// Whether a call of `expect` with [arguments] is always true.
  static bool _isAlwaysTrue(ArgumentList arguments) {
    final positional = [
      for (final argument in arguments.arguments)
        if (argument is! NamedArgument)
          argument.argumentExpression.unParenthesized,
    ];
    if (positional.length != 2) return false;
    final actual = positional.first;
    final matcher = _withoutEquals(positional.last);
    return _samePlainOperands(actual, matcher) ||
        _isMatcherOfLiteral(actual, matcher) ||
        (_alwaysHolds(actual) && _standsForTrue(matcher));
  }

  /// What [matcher] compares with: the argument of `equals(…)`, and [matcher]
  /// itself when it is anything else.
  static Expression _withoutEquals(Expression matcher) {
    if (matcher is MethodInvocation &&
        matcher.realTarget == null &&
        matcher.methodName.name == _equals) {
      if (matcher.argumentList.arguments case [
        final expected,
      ] when expected is! NamedArgument) {
        return expected.argumentExpression.unParenthesized;
      }
    }
    return matcher;
  }

  /// Whether [condition] holds whatever the program does: it is the literal
  /// `true`, or `==` between two same plain operands.
  static bool _alwaysHolds(Expression condition) => switch (condition) {
    BooleanLiteral(:final value) => value,
    BinaryExpression(:final operator, :final leftOperand, :final rightOperand)
        when operator.type == TokenType.EQ_EQ =>
      _samePlainOperands(
        leftOperand.unParenthesized,
        rightOperand.unParenthesized,
      ),
    _ => false,
  };

  static bool _standsForTrue(Expression matcher) => switch (matcher) {
    BooleanLiteral(:final value) => value,
    SimpleIdentifier(:final name) => name == _isTrue,
    _ => false,
  };

  /// Whether [matcher] is the matcher that the literal [actual] always
  /// satisfies.
  static bool _isMatcherOfLiteral(Expression actual, Expression matcher) {
    if (matcher is! SimpleIdentifier || !_isLiteral(actual)) return false;
    return switch (actual) {
      BooleanLiteral(value: true) =>
        matcher.name == _isTrue || matcher.name == _isNotNull,
      BooleanLiteral(value: false) =>
        matcher.name == _isFalse || matcher.name == _isNotNull,
      NullLiteral() => matcher.name == _isNull,
      _ => matcher.name == _isNotNull,
    };
  }

  /// Whether [a] and [b] are one plain operand written twice.
  static bool _samePlainOperands(Expression a, Expression b) =>
      _isPlainOperand(a) && a.toSource() == b.toSource();

  /// Whether [expression] is a literal or a chain of names.
  static bool _isPlainOperand(Expression expression) =>
      _isLiteral(expression) || _isChainOfNames(expression);

  static bool _isLiteral(Expression expression) => switch (expression) {
    BooleanLiteral() ||
    NullLiteral() ||
    IntegerLiteral() ||
    DoubleLiteral() ||
    SimpleStringLiteral() => true,
    PrefixExpression(:final operator, :final operand)
        when operator.type == TokenType.MINUS =>
      operand is IntegerLiteral || operand is DoubleLiteral,
    _ => false,
  };

  static bool _isChainOfNames(Expression expression) => switch (expression) {
    SimpleIdentifier() ||
    PrefixedIdentifier() ||
    ThisExpression() ||
    SuperExpression() => true,
    PropertyAccess(:final target?) => _isChainOfNames(target.unParenthesized),
    _ => false,
  };

  static const _expectFunctions = {'expect', 'expectLater'};
  static const _equals = 'equals';
  static const _isTrue = 'isTrue';
  static const _isFalse = 'isFalse';
  static const _isNull = 'isNull';
  static const _isNotNull = 'isNotNull';
}
