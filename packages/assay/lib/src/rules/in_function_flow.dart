/// What the rules of security follow of a value inside one function:
/// whether an expression is made from a value that a rule looks for, such
/// as a text named for a password or a link from outside the app.
library;

import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/token.dart';
import 'package:analyzer/dart/ast/visitor.dart';
import 'package:analyzer/dart/element/element.dart';
import 'package:assay/src/rules/package_members.dart';
import 'package:assay/src/rules/variable_values.dart';

/// The flow of a value inside one function: from the expressions that
/// [isSource] accepts to the expressions made from them.
///
/// An expression is made from a source where it is one, or where it keeps
/// the value of a part that is made from one: in parentheses, by `!`, as
/// either side of `??` and of `+`, interpolated, among adjacent strings,
/// cast by `as`, made a text by `toString()`, or parsed by `Uri.parse` or
/// `Uri.tryParse`; and where it reads a local variable that is final or
/// that its function does not write again, whose initializer is made from
/// one, or a field that the function holding the read assigns a value
/// made from one. A parameter is never followed further, and any other
/// call ends the flow: a call of project code (`mask(token)`) may make
/// anything of the value. [alsoThrough] names the further parts of an
/// expression whose value it keeps, for a rule that follows more than
/// that, such as [sdkCallParts].
///
/// The flow stays inside the function: what another function does with a
/// value, and what a value was before a function was called, is not seen.
final class InFunctionFlow {
  /// Creates the flow from the expressions that [isSource] accepts, which
  /// follows a value through the parts that [alsoThrough] names as well.
  const InFunctionFlow(this.isSource, {this.alsoThrough = _noParts});

  /// Whether an expression is a source of the flow.
  final bool Function(Expression expression) isSource;

  /// The parts of an expression whose value it keeps, beyond those that
  /// every flow follows.
  final Iterable<Expression> Function(Expression expression) alsoThrough;

  /// Whether [expression] is made from a source of the flow.
  bool reaches(Expression expression) => sourceOf(expression) != null;

  /// The first source of the flow that [expression] is made from, or
  /// `null` where it is made from none.
  Expression? sourceOf(Expression expression) => _sourceOf(expression, 0);

  Expression? _sourceOf(Expression expression, int depth) {
    if (depth > _deepest) return null;
    if (isSource(expression)) return expression;
    final parts = [
      ..._keptParts(expression),
      ...alsoThrough(expression),
      ..._valuesReadBy(expression),
    ];
    for (final part in parts) {
      final source = _sourceOf(part, depth + 1);
      if (source != null) return source;
    }
    return null;
  }
}

/// How many steps a value is followed through.
const _deepest = 12;

Iterable<Expression> _noParts(Expression expression) => const [];

const _uri = KnownClass('dart:core', 'Uri');

/// The parts of [expression] whose value it keeps, by the forms that every
/// flow follows.
List<Expression> _keptParts(Expression expression) => switch (expression) {
  ParenthesizedExpression(:final expression) => [expression],
  PostfixExpression(:final operator, :final operand)
      when operator.type == TokenType.BANG =>
    [operand],
  BinaryExpression(:final operator, :final leftOperand, :final rightOperand)
      when operator.type == TokenType.QUESTION_QUESTION ||
          operator.type == TokenType.PLUS =>
    [leftOperand, rightOperand],
  final StringInterpolation interpolation => _interpolatedIn(interpolation),
  AdjacentStrings(:final strings) => strings,
  AsExpression(:final expression) => [expression],
  final MethodInvocation call => _keptByCall(call),
  _ => const [],
};

/// The expressions that [interpolation] interpolates.
List<Expression> _interpolatedIn(StringInterpolation interpolation) => [
  for (final element in interpolation.elements)
    if (element is InterpolationExpression) element.expression,
];

/// The part of [call] whose value it keeps: the receiver of `toString()`,
/// or the text that `Uri.parse` or `Uri.tryParse` parses.
List<Expression> _keptByCall(MethodInvocation call) {
  final arguments = call.argumentList;
  if (call.methodName.name == 'toString' && arguments.arguments.isEmpty) {
    return [?call.target];
  }
  return _uri.hasMember(call.methodName.element, const {'parse', 'tryParse'})
      ? [?positionalArgument(arguments, 0)]
      : const [];
}

/// The values that [expression] reads where it reads a variable that the
/// flow follows: the initializer of a local variable that keeps it, or
/// each value that the function holding the read assigns to a field.
List<Expression> _valuesReadBy(Expression expression) {
  final variable = variableReadBy(expression);
  if (variable == null ||
      variable is FormalParameterElement ||
      variable.isConst) {
    return const [];
  }
  if (variable is LocalVariableElement) {
    final unit = expression.root;
    final value = unit is CompilationUnit
        ? initialValueOf(expression, unit)
        : null;
    return [?value];
  }
  final body = outermostBodyOf(expression);
  if (body == null) return const [];
  final assigned = _Assignments(variable.baseElement);
  body.accept(assigned);
  return assigned.values;
}

/// Collects the values that plain assignments give one variable.
final class _Assignments extends RecursiveAstVisitor<void> {
  _Assignments(this._variable);

  final Element _variable;

  final List<Expression> values = [];

  @override
  void visitAssignmentExpression(AssignmentExpression node) {
    final written = switch (node.writeElement?.baseElement) {
      SetterElement(:final variable) => variable.baseElement,
      final Element element => element,
      null => null,
    };
    if (node.operator.type == TokenType.EQ && written == _variable) {
      values.add(node.rightHandSide);
    }
    super.visitAssignmentExpression(node);
  }
}

/// The parts of [expression] whose value a call of the SDK keeps: the
/// receiver and the arguments of a method or a constructor of a library of
/// the SDK (`String.fromCharCodes`, `List.generate`, `join`), the list
/// and the index of an index of one (`chars[i]`), and what a function
/// literal returns, which such a call is given.
///
/// A rule that follows a value through them takes everything the SDK makes
/// of a value as made from it: a text that a random number picks the
/// letters of, or the bytes of a text.
Iterable<Expression> sdkCallParts(Expression expression) =>
    switch (expression) {
      IndexExpression(:final target?, :final index, :final element)
          when _isOfSdk(element) =>
        [target, index],
      MethodInvocation(:final target, :final methodName, :final argumentList)
          when _isOfSdk(methodName.element) =>
        [?target, ..._argumentsOf(argumentList)],
      InstanceCreationExpression(:final constructorName, :final argumentList)
          when _isOfSdk(constructorName.element) =>
        _argumentsOf(argumentList),
      FunctionExpression(:final body) => returnedBy(body),
      _ => const [],
    };

/// Whether [element] is declared in a library of the SDK.
bool _isOfSdk(Element? element) =>
    element?.library?.uri.isScheme('dart') ?? false;

/// The value of each argument of [arguments], without its label.
List<Expression> _argumentsOf(ArgumentList arguments) => [
  for (final argument in arguments.arguments) argument.argumentExpression,
];

/// What [body], the body of a function, returns: its expression, or the
/// value of each of its `return` statements outside of the function
/// literals inside it.
List<Expression> returnedBy(FunctionBody body) {
  if (body is ExpressionFunctionBody) return [body.expression];
  final returned = _Returns();
  body.accept(returned);
  return returned.values;
}

/// Collects what the `return` statements of one function return, outside
/// of the function literals inside it.
final class _Returns extends RecursiveAstVisitor<void> {
  final List<Expression> values = [];

  @override
  void visitReturnStatement(ReturnStatement node) {
    if (node.expression case final value?) values.add(value);
  }

  @override
  void visitFunctionExpression(FunctionExpression node) {}
}
