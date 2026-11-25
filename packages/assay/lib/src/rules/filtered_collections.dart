/// Which collections are made by a filter, and whether the code around a
/// read of one shows that it holds an element.
library;

import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/visitor.dart';
import 'package:analyzer/dart/element/element.dart';
import 'package:assay/src/rules/conditions_around.dart';
import 'package:assay/src/rules/local_flow.dart';
import 'package:assay/src/rules/same_code.dart';

/// The members that make a collection with an element out of one with an
/// element, and keep a filtered one filtered.
const _keepingElements = {
  'keys',
  'values',
  'entries',
  'map',
  'cast',
  'toList',
  'toSet',
  'reversed',
  'followedBy',
};

/// The members of the core library that keep the elements a test lets
/// pass, so that they may keep none.
const _filters = {'where', 'whereType', 'skipWhile', 'takeWhile'};

/// The members that test a collection for elements.
const _emptinessTests = {'isEmpty', 'isNotEmpty', 'length'};

/// The methods that give a collection an element.
const _adding = {'add', 'insert', 'addFirst', 'addLast'};

/// The code that [collection] is made of, from itself down to the call of
/// a filter it is made by: through members that keep elements and local
/// variables that are not assigned again. Empty where no filter of the
/// core library makes it.
List<Expression> filteredChainOf(Expression collection) {
  final chain = <Expression>[];
  Expression? value = collection.unParenthesized;
  while (value != null) {
    chain.add(value);
    if (_isFilter(value)) return chain;
    value = _sourceOf(value) ?? _unchangedValueOf(value)?.unParenthesized;
  }
  return const [];
}

/// Whether [value] is a call of a filter of the SDK.
bool _isFilter(Expression value) => switch (value) {
  MethodInvocation(:final methodName) =>
    _filters.contains(methodName.name) && _isOfSdk(methodName.element),
  PropertyAccess(:final propertyName) =>
    propertyName.name == 'nonNulls' && _isOfSdk(propertyName.element),
  PrefixedIdentifier(:final identifier) =>
    identifier.name == 'nonNulls' && _isOfSdk(identifier.element),
  _ => false,
};

bool _isOfSdk(Element? element) {
  final library = element?.library;
  return library != null &&
      (library.isDartCore || library.uri.toString() == 'dart:collection');
}

/// Whether one of [tested] is shown to hold an element where it is read
/// at [at]: by a test or an addition around [at].
bool isShownNonEmpty(List<Expression> tested, {required AstNode at}) {
  var child = at;
  for (
    var parent = child.parent;
    parent != null && parent is! CompilationUnit;
    child = parent, parent = parent.parent
  ) {
    if (_showsAround(parent, child, tested)) return true;
  }
  return false;
}

/// The value that [value], a local variable that nothing assigns again,
/// is declared with in its function; `null` for anything else.
Expression? _unchangedValueOf(Expression value) {
  final local = localNamedBy(value);
  final body = enclosingBodyOf(value);
  if (local is! LocalVariableElement || body == null) return null;
  if (localsWrittenIn(body).contains(local)) return null;
  final finder = _DeclarationFinder(local);
  body.accept(finder);
  return finder.value;
}

/// Finds the value one local variable is declared with.
final class _DeclarationFinder extends RecursiveAstVisitor<void> {
  _DeclarationFinder(this._local);

  final Element _local;

  Expression? value;

  @override
  void visitVariableDeclaration(VariableDeclaration node) {
    if (node.declaredFragment?.element == _local) value = node.initializer;
    super.visitVariableDeclaration(node);
  }
}

/// The collection [value] is made from by a member that keeps elements, or
/// `null`.
Expression? _sourceOf(Expression value) => switch (value) {
  MethodInvocation(:final methodName, :final realTarget?)
      when _keepingElements.contains(methodName.name) =>
    realTarget,
  PropertyAccess(:final propertyName, :final realTarget)
      when _keepingElements.contains(propertyName.name) =>
    realTarget,
  PrefixedIdentifier(:final identifier, :final prefix)
      when _keepingElements.contains(identifier.name) =>
    prefix,
  _ => null,
}?.unParenthesized;

/// Whether [parent], around [child], tests one of [tested] for elements,
/// goes over one of them in a loop, or gives one an element first.
bool _showsAround(AstNode parent, AstNode child, List<Expression> tested) =>
    switch (parent) {
      ForStatement(forLoopParts: ForEachParts(:final iterable)) => _isAny(
        iterable,
        tested,
      ),
      Block(:final statements) =>
        statements
            .takeWhile((statement) => !identical(statement, child))
            .any((statement) => _showsBefore(statement, tested)),
      _ => switch (conditionOver(parent, child)) {
        final condition? => _testsAny(condition, tested),
        null => false,
      },
    };

/// Whether [statement], before a read in its block, tests one of [tested]
/// or gives one an element.
bool _showsBefore(Statement statement, List<Expression> tested) =>
    switch (statement) {
      IfStatement(:final expression) => _testsAny(expression, tested),
      AssertStatement(:final condition) => _testsAny(condition, tested),
      ExpressionStatement(:final expression) => _addsToAny(expression, tested),
      _ => false,
    };

bool _addsToAny(Expression expression, List<Expression> tested) {
  final call = expression.unParenthesized;
  return call is MethodInvocation &&
      _adding.contains(call.methodName.name) &&
      _isAny(call.realTarget, tested);
}

bool _isAny(Expression? expression, List<Expression> tested) =>
    expression != null &&
    tested.any(
      (collection) => sameCode(expression.unParenthesized, collection),
    );

/// Whether [node] reads `isEmpty`, `isNotEmpty` or `length` of one of
/// [tested].
bool _testsAny(AstNode node, List<Expression> tested) {
  final finder = _EmptinessTests(tested);
  node.accept(finder);
  return finder.found;
}

/// Finds a test of one of the collections for elements.
final class _EmptinessTests extends RecursiveAstVisitor<void> {
  _EmptinessTests(this._tested);

  final List<Expression> _tested;

  bool found = false;

  @override
  void visitPropertyAccess(PropertyAccess node) {
    if (_emptinessTests.contains(node.propertyName.name) &&
        _isAny(node.realTarget, _tested)) {
      found = true;
    }
    super.visitPropertyAccess(node);
  }

  @override
  void visitPrefixedIdentifier(PrefixedIdentifier node) {
    if (_emptinessTests.contains(node.identifier.name) &&
        _isAny(node.prefix, _tested)) {
      found = true;
    }
    super.visitPrefixedIdentifier(node);
  }
}
