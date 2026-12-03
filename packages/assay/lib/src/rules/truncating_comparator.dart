import 'package:analysis_server_plugin/edit/change_builder/change_builder.dart';
import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/precedence.dart';
import 'package:analyzer/dart/ast/token.dart';
import 'package:analyzer/dart/ast/visitor.dart';
import 'package:analyzer/dart/element/element.dart';
import 'package:analyzer/dart/element/type.dart';
import 'package:analyzer/source/source_range.dart';
import 'package:assay/src/configuration/configuration.dart' show Preset;
import 'package:assay/src/rule_core/resolved_unit.dart';
import 'package:assay/src/rule_core/rule.dart';
import 'package:assay/src/rule_core/rule_fix.dart';
import 'package:assay/src/rule_core/rule_parameters.dart';
import 'package:assay/src/rule_core/tier.dart';
import 'package:assay/src/rule_core/violation.dart';
import 'package:assay/src/rules/statement_unwrapping.dart';

/// The members of the numbers of `dart:core` that cut a number to an `int`.
const _truncations = {'toInt', 'round', 'floor', 'ceil', 'truncate'};

/// Reports a comparator that returns the difference of two numbers cut to
/// an `int`: `(a, b) => (a.price - b.price).toInt()`. Two values less than
/// 1 apart then compare as equal, and the order comes out wrong.
///
/// A returned value is reported where it is `toInt()`, `round()`,
/// `floor()`, `ceil()` or `truncate()` applied directly to a subtraction of
/// two numbers of which at least one is a `double` or a `num`, also as a
/// branch of a conditional or a case of a `switch` expression that is
/// returned. A difference of two `int` values is exact and is left alone,
/// and so is anything else, such as `(a - b).sign.toInt()`.
///
/// A comparator is:
///
/// - a function literal or a tear-off given where a function of the type
///   `int Function(T, T)` is taken, two parameters of one type, as the
///   type is declared: an argument of `sort`, of `binarySearch`, of the
///   constructor of a `SplayTreeMap` or a `SplayTreeSet`, of any parameter
///   declared with that type, or the value of a variable written with that
///   type, such as a `Comparator`, which it initializes or is assigned to.
///   A parameter declared to take a function that returns a type parameter,
///   as those of `reduce` and `fold` do, takes no comparator, whatever the
///   type argument of the call;
/// - a method named `compareTo`.
///
/// A violation covers the returned value. Its fix compares the two numbers
/// instead: `(x - y).toInt()` becomes `x.compareTo(y)`.
final class TruncatingComparator extends Rule {
  /// Creates the rule.
  const TruncatingComparator();

  @override
  String get name => 'truncating_comparator';

  @override
  Tier get tier => Tier.blocking;

  @override
  RuleScope get scope => RuleScope.dart;

  @override
  Preset get lowestPreset => Preset.recommended;

  @override
  String get message =>
      'This comparator cuts the difference of two numbers to an int, so two '
      'values less than 1 apart compare as equal and the order comes out '
      'wrong.';

  @override
  String get howToFix =>
      "Compare the two numbers: 'a.price.compareTo(b.price)'.";

  @override
  RuleFix get fix => const RuleFix(
    description: "Compare with 'compareTo'",
    write: _compare,
    isAvailableAt: _isComparable,
  );

  @override
  List<Violation> violationsIn(ResolvedUnit unit, RuleParameters parameters) {
    final comparators = _Comparators();
    unit.unit.accept(comparators);
    unit.unit.accept(_TornOffDeclarations(comparators));
    final returned = <MethodInvocation>[];
    for (final body in comparators.bodies) {
      for (final value in _returnedValuesOf(body)) {
        if (_truncatedDifference(value) case final cut?) returned.add(cut);
      }
    }
    return [for (final cut in returned) violationAt(unit, cut)];
  }
}

/// Collects the bodies of the comparators of a unit that are written where
/// they are taken, function literals and `compareTo` methods, and the
/// functions and methods torn off where a comparator is taken.
final class _Comparators extends RecursiveAstVisitor<void> {
  /// The bodies of the comparators, each once, in the order found.
  final Set<FunctionBody> bodies = {};

  /// The functions and methods torn off where a comparator is taken.
  final Set<Element> tornOff = {};

  @override
  void visitFunctionExpression(FunctionExpression node) {
    if (_takesComparator(node)) bodies.add(node.body);
    super.visitFunctionExpression(node);
  }

  @override
  void visitMethodDeclaration(MethodDeclaration node) {
    if (node.name.lexeme == 'compareTo' &&
        !node.isGetter &&
        !node.isSetter &&
        !node.isStatic) {
      bodies.add(node.body);
    }
    super.visitMethodDeclaration(node);
  }

  @override
  void visitSimpleIdentifier(SimpleIdentifier node) {
    _judgeTearOff(node);
    super.visitSimpleIdentifier(node);
  }

  @override
  void visitPrefixedIdentifier(PrefixedIdentifier node) {
    _judgeTearOff(node);
    super.visitPrefixedIdentifier(node);
  }

  @override
  void visitPropertyAccess(PropertyAccess node) {
    _judgeTearOff(node);
    super.visitPropertyAccess(node);
  }

  @override
  void visitFunctionReference(FunctionReference node) {
    _judgeTearOff(node);
    super.visitFunctionReference(node);
  }

  void _judgeTearOff(Expression node) {
    final element = _tornOffBy(node);
    if (element != null && _takesComparator(node)) {
      tornOff.add(element.baseElement);
    }
  }
}

/// Adds the body of each function and method of a unit that is torn off
/// where a comparator is taken to the bodies of [_comparators].
final class _TornOffDeclarations extends RecursiveAstVisitor<void> {
  _TornOffDeclarations(this._comparators);

  final _Comparators _comparators;

  @override
  void visitFunctionDeclaration(FunctionDeclaration node) {
    if (_isTornOff(node.declaredFragment?.element)) {
      _comparators.bodies.add(node.functionExpression.body);
    }
    super.visitFunctionDeclaration(node);
  }

  @override
  void visitMethodDeclaration(MethodDeclaration node) {
    if (_isTornOff(node.declaredFragment?.element)) {
      _comparators.bodies.add(node.body);
    }
    super.visitMethodDeclaration(node);
  }

  bool _isTornOff(Element? element) =>
      element != null && _comparators.tornOff.contains(element.baseElement);
}

/// The function or the method that [node] tears off, or `null` where it
/// tears off none.
ExecutableElement? _tornOffBy(Expression node) {
  final element = switch (node) {
    FunctionReference(:final function) => _tornOffBy(function),
    Identifier(:final element) => element,
    PropertyAccess(:final propertyName) => propertyName.element,
    _ => null,
  };
  return switch (element) {
    final TopLevelFunctionElement function => function,
    final LocalFunctionElement function => function,
    final MethodElement method => method,
    _ => null,
  };
}

/// Whether [node], with the parentheses around it, stands where a
/// comparator is taken: an argument of a parameter of a comparator type,
/// the initializer of a variable written with one, or the value assigned to
/// such a variable.
///
/// The type is the one declared, before the type arguments of a call or of
/// a class are put in: `reduce` and `fold` take a function that returns
/// the type of the elements, or of the result, which is an `int` only for
/// some calls, and their callbacks are no comparators.
bool _takesComparator(Expression node) {
  var outer = node;
  for (
    var parent = outer.parent;
    parent is ParenthesizedExpression;
    parent = parent.parent
  ) {
    outer = parent;
  }
  final taken = switch (outer.parent) {
    NamedArgument(:final correspondingParameter) =>
      correspondingParameter?.baseElement.type,
    ArgumentList() => outer.correspondingParameter?.baseElement.type,
    VariableDeclaration(
      :final declaredFragment,
      parent: VariableDeclarationList(type: _?),
    ) =>
      declaredFragment?.element.type,
    AssignmentExpression(:final rightHandSide, :final writeElement)
        when rightHandSide == outer =>
      _declaredTypeOf(writeElement),
    _ => null,
  };
  return _isComparatorType(taken);
}

/// The type declared for [written], the variable, the field or the setter
/// that an assignment writes.
DartType? _declaredTypeOf(Element? written) => switch (written?.baseElement) {
  SetterElement(:final variable) => variable.type,
  final VariableElement variable => variable.type,
  _ => null,
};

/// Whether [type] is the type of a comparator: a function that takes two
/// positional parameters of one type and returns an `int`.
bool _isComparatorType(DartType? type) {
  if (type is! FunctionType || !type.returnType.isDartCoreInt) return false;
  final positional = [
    for (final parameter in type.formalParameters)
      if (parameter.isPositional) parameter.type,
  ];
  return positional.length == 2 && positional.first == positional.last;
}

/// The values that [body] returns: its expression where it is an arrow
/// body, and the expressions of its `return` statements otherwise, not
/// those of the functions inside it. A conditional and a `switch`
/// expression give the value of each of their branches.
List<Expression> _returnedValuesOf(FunctionBody body) {
  final returned = switch (body) {
    ExpressionFunctionBody(:final expression) => [expression],
    final BlockFunctionBody block => _Returns.of(block),
    _ => const <Expression>[],
  };
  return [for (final value in returned) ..._branchesOf(value)];
}

/// The values [value] can give: the values of the branches of a
/// conditional or of the cases of a `switch` expression, and [value]
/// itself otherwise.
Iterable<Expression> _branchesOf(Expression value) =>
    switch (value.unParenthesized) {
      ConditionalExpression(:final thenExpression, :final elseExpression) => [
        ..._branchesOf(thenExpression),
        ..._branchesOf(elseExpression),
      ],
      SwitchExpression(:final cases) => [
        for (final branch in cases) ..._branchesOf(branch.expression),
      ],
      final other => [other],
    };

/// Collects the values of the `return` statements of a block body, not
/// those of the functions inside it.
final class _Returns extends RecursiveAstVisitor<void> {
  final List<Expression> _values = [];

  static List<Expression> of(BlockFunctionBody body) {
    final returns = _Returns();
    body.block.accept(returns);
    return returns._values;
  }

  @override
  void visitReturnStatement(ReturnStatement node) {
    if (node.expression case final value?) _values.add(value);
  }

  @override
  void visitFunctionExpression(FunctionExpression node) {}

  @override
  void visitFunctionDeclarationStatement(FunctionDeclarationStatement node) {}
}

/// [value] where it cuts the difference of two numbers, at least one of
/// them a `double` or a `num`, to an `int`, and `null` otherwise.
MethodInvocation? _truncatedDifference(Expression value) {
  if (value is! MethodInvocation || !_isTruncation(value)) return null;
  final difference = value.target?.unParenthesized;
  if (difference is! BinaryExpression ||
      difference.operator.type != TokenType.MINUS) {
    return null;
  }
  final types = [
    difference.leftOperand.staticType,
    difference.rightOperand.staticType,
  ];
  return types.every(_isNumber) && !types.every(_isInt) ? value : null;
}

/// Whether [call] cuts a number of `dart:core` to an `int`.
bool _isTruncation(MethodInvocation call) =>
    _truncations.contains(call.methodName.name) &&
    call.argumentList.arguments.isEmpty &&
    !call.isCascaded &&
    (call.methodName.element?.library?.isDartCore ?? false);

bool _isNumber(DartType? type) =>
    type != null &&
    (type.isDartCoreInt || type.isDartCoreDouble || type.isDartCoreNum);

bool _isInt(DartType? type) => type?.isDartCoreInt ?? false;

/// The cut difference of the violation at [site], with its subtraction,
/// where no comment stands in it.
(MethodInvocation, BinaryExpression)? _differenceAt(FixSite site) {
  final node = site.unit.unit.nodeCovering(
    offset: site.offset,
    length: site.length,
  );
  if (node is! MethodInvocation ||
      node.offset != site.offset ||
      node.length != site.length ||
      hasCommentBetween(node.beginToken.next ?? node.endToken, node.endToken)) {
    return null;
  }
  final difference = node.target?.unParenthesized;
  return difference is BinaryExpression ? (node, difference) : null;
}

bool _isComparable(FixSite site) => _differenceAt(site) != null;

void _compare(FixSite site, DartFileEditBuilder builder) {
  final found = _differenceAt(site);
  if (found == null) return;
  final (cut, difference) = found;
  final content = site.unit.content;
  String text(Expression expression) =>
      content.substring(expression.offset, expression.end);
  final left = difference.leftOperand;
  final receiver = left.precedence >= Precedence.postfix
      ? text(left)
      : '(${text(left)})';
  final argument = text(difference.rightOperand.unParenthesized);
  builder.addSimpleReplacement(
    SourceRange(cut.offset, cut.length),
    '$receiver.compareTo($argument)',
  );
}
