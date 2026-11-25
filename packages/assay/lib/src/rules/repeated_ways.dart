/// The two shapes of a choice that decides nothing which `no_equal_branches`
/// finds beside its identical branches and its repeated conditions of one
/// chain: an `if` whose branch does what follows it anyway, and an inner
/// `if` that repeats the condition of an enclosing one.
library;

import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/visitor.dart';
import 'package:analyzer/dart/element/element.dart';
import 'package:assay/src/rules/local_flow.dart';
import 'package:assay/src/rules/repeatable.dart';
import 'package:assay/src/rules/same_code.dart';

/// Whether [node], an `if` statement with no `else` and no `case`, has a
/// branch that leaves and that the statements after it repeat:
/// `if (ready) return value; return value;`.
///
/// The branch is one statement or a block of them, and its last statement
/// leaves: a `return`, a `throw`, a `rethrow`, a `break` or a `continue`.
/// The statements that follow the `if` in its block are, one by one, the
/// same code as those of the branch, as `no_equal_branches` compares
/// branches. Whatever the condition says, the same code runs and leaves the
/// same way.
bool repeatsWhatFollows(IfStatement node) {
  final block = node.parent;
  if (node.elseStatement != null ||
      node.caseClause != null ||
      block is! Block) {
    return false;
  }
  final branch = switch (node.thenStatement) {
    Block(:final statements) => statements,
    final single => [single],
  };
  if (branch.isEmpty || !_leaves(branch.last)) return false;
  final after = block.statements
      .skip(block.statements.indexOf(node) + 1)
      .toList();
  return after.length >= branch.length && _sameStatements(branch, after);
}

/// Whether the first statements of [after] are, one by one, the same code
/// as [branch].
bool _sameStatements(List<Statement> branch, List<Statement> after) {
  for (var index = 0; index < branch.length; index++) {
    if (!sameCode(branch[index], after[index])) return false;
  }
  return true;
}

/// Whether [statement] leaves the code it stands in, whatever comes after.
bool _leaves(Statement statement) => switch (statement) {
  ReturnStatement() || BreakStatement() || ContinueStatement() => true,
  ExpressionStatement(:final expression) =>
    expression is ThrowExpression || expression is RethrowExpression,
  _ => false,
};

/// The conditions of the `if` statements inside the branch of [outer] that
/// repeat its condition, where nothing can have changed what it tests: so
/// each of them always holds.
///
/// The condition of [outer] has no `case` and is repeatable: it reads only
/// literals, constants, locals, parameters, `final` fields and the members
/// of the core library that only read. No local variable or parameter it
/// reads is written anywhere in the branch, nor mentioned by a closure or
/// a local function of the function that declares it, whose call could
/// write it unseen. An inner `if` inside a closure of the branch, which may
/// run later, is not judged.
List<Expression> innerRepeatsOf(IfStatement outer) {
  final condition = outer.expression;
  if (outer.caseClause != null ||
      !isRepeatable(condition) ||
      !_isSettledIn(outer)) {
    return const [];
  }
  final finder = _InnerRepeatFinder(condition);
  outer.thenStatement.accept(finder);
  return finder.repeats;
}

/// Whether no local variable or parameter that the condition of [outer]
/// reads can change within its branch.
bool _isSettledIn(IfStatement outer) {
  final read = localsMentionedIn(outer.expression);
  if (localsWrittenIn(outer.thenStatement).any(read.contains)) return false;
  return read.every((variable) {
    final declaring = _declaringFunctionOf(outer, variable);
    return declaring != null && !isCapturedIn(declaring, variable);
  });
}

/// The body of the function around [node] that declares [variable], or
/// `null` where none of them does.
FunctionBody? _declaringFunctionOf(AstNode node, Element variable) {
  final offset = variable.firstFragment.nameOffset;
  if (offset == null) return null;
  for (AstNode? around = node; around != null; around = around.parent) {
    final body = switch (around) {
      FunctionExpression(:final body) ||
      MethodDeclaration(:final body) ||
      ConstructorDeclaration(:final body) => body,
      _ => null,
    };
    if (body != null && around.offset <= offset && offset < around.end) {
      return body;
    }
  }
  return null;
}

/// Finds the `if` statements whose condition is a given one, outside of
/// closures and local functions.
final class _InnerRepeatFinder extends RecursiveAstVisitor<void> {
  _InnerRepeatFinder(this._condition);

  final Expression _condition;

  /// The conditions found, in source order.
  final List<Expression> repeats = [];

  @override
  void visitIfStatement(IfStatement node) {
    if (node.caseClause == null && sameCode(node.expression, _condition)) {
      repeats.add(node.expression);
    }
    super.visitIfStatement(node);
  }

  @override
  void visitFunctionExpression(FunctionExpression node) {}

  @override
  void visitFunctionDeclarationStatement(FunctionDeclarationStatement node) {}
}
