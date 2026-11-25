import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/token.dart';
import 'package:analyzer/dart/ast/visitor.dart';
import 'package:analyzer/dart/element/element.dart';
import 'package:assay/src/configuration/configuration.dart' show Preset;
import 'package:assay/src/rule_core/resolved_unit.dart';
import 'package:assay/src/rule_core/rule.dart';
import 'package:assay/src/rule_core/rule_parameters.dart';
import 'package:assay/src/rule_core/tier.dart';
import 'package:assay/src/rule_core/violation.dart';
import 'package:assay/src/rules/local_flow.dart';
import 'package:assay/src/rules/movable_value.dart';

/// Reports a local variable declared in a block of which only one inner
/// block uses it:
///
/// ```dart
/// final label = 'Total';
/// if (showTotal) {
///   print('$label: $sum');
/// }
/// ```
///
/// The reader carries `label` through the code before the inner block to
/// learn that only that block needs it. Declared at the start of that
/// block, it says where it is needed.
///
/// Only where moving the declaration there changes nothing that runs:
/// the variable has no initializer, or one that does nothing and reads
/// nothing that can change before the inner block (see [isMovableValue]):
/// no local variable it reads is written on the way, by a statement
/// between or by the statement that holds the inner block, nor
/// mentioned by any closure or local function of the function. The inner
/// block is a block, not a single statement, and is no body of a loop
/// or of a function literal, nor inside one between: there the
/// declaration would run once per pass or per call. Nothing the inner
/// block declares may have the name of the variable or of a name its
/// initializer reads. A variable declared `late`, or with others in one
/// declaration, is not reported.
///
/// A violation covers the name of the variable. There is no fix: where
/// in the inner block the declaration reads best is the author's.
final class LocalDeclaredOutsideItsBlock extends Rule {
  /// Creates the rule.
  const LocalDeclaredOutsideItsBlock();

  @override
  String get name => 'local_declared_outside_its_block';

  @override
  Tier get tier => Tier.advisory;

  @override
  RuleScope get scope => RuleScope.dart;

  @override
  Preset get lowestPreset => Preset.strict;

  @override
  String get message =>
      'Only one inner block uses this variable, so it can be declared '
      'there, where it is needed.';

  @override
  String get howToFix =>
      'Declare the variable at the start of the block that uses it.';

  @override
  List<Violation> violationsIn(ResolvedUnit unit, RuleParameters parameters) {
    final names = <Token>[];
    unit.unit.accept(_FarDeclarations(names));
    return [for (final name in names) violationAt(unit, name)];
  }
}

/// Collects the name of each local variable that one inner block of its
/// block alone uses and that can move there.
final class _FarDeclarations extends RecursiveAstVisitor<void> {
  _FarDeclarations(this._names);

  final List<Token> _names;

  @override
  void visitBlock(Block node) {
    final statements = node.statements;
    for (final (index, statement) in statements.indexed) {
      if (statement is VariableDeclarationStatement &&
          _canMoveInward(statements, index, node)) {
        _names.add(statement.variables.variables.single.name);
      }
    }
    super.visitBlock(node);
  }
}

/// Whether the declaration at [index] of [statements], the statements of
/// [outer], is of a variable that one inner block alone uses and that
/// can move there unchanged.
bool _canMoveInward(List<Statement> statements, int index, Block outer) {
  final variable = _movableVariableOf(statements[index]);
  final element = variable?.declaredFragment?.element;
  if (variable == null || element == null) return false;
  final later = statements.sublist(index + 1);
  final users = [
    for (final statement in later)
      if (_usesOf(statement, element).isNotEmpty) statement,
  ];
  if (users.length != 1) return false;
  final holder = users.single;
  final inner = _innerBlockOf(_usesOf(holder, element), outer);
  final initializer = variable.initializer;
  return inner != null &&
      _isSettledUntil(initializer, later.sublist(0, later.indexOf(holder)), (
        holder: holder,
        inner: inner,
      )) &&
      !_declaresAny(inner, {variable.name.lexeme, ..._namesIn(initializer)});
}

/// The one variable that [statement] declares, where it is a declaration
/// of one variable that is not `late` and has no initializer or one that
/// can move; `null` otherwise.
VariableDeclaration? _movableVariableOf(Statement statement) {
  if (statement is! VariableDeclarationStatement) return null;
  final list = statement.variables;
  if (list.isLate || list.variables.length != 1) return null;
  final variable = list.variables.single;
  final initializer = variable.initializer;
  return initializer == null || isMovableValue(initializer) ? variable : null;
}

/// The names in [node] that refer to [element].
List<SimpleIdentifier> _usesOf(AstNode node, Element element) {
  final uses = <SimpleIdentifier>[];
  node.accept(_Uses(element, uses));
  return uses;
}

/// The innermost block below [outer] that holds every one of [uses] and
/// runs at most once each time [outer] runs, or `null` where there is
/// none.
Block? _innerBlockOf(List<SimpleIdentifier> uses, Block outer) {
  List<Block> blocksAbove(AstNode node) => [
    for (var at = node.parent; at != null && at != outer; at = at.parent)
      if (at is Block) at,
  ];
  var shared = blocksAbove(uses.first);
  for (final use in uses.skip(1)) {
    final above = blocksAbove(use).toSet();
    shared = [
      for (final block in shared)
        if (above.contains(block)) block,
    ];
  }
  for (final block in shared) {
    if (_isReachedOnce(block, outer)) return block;
  }
  return null;
}

/// Whether [inner] runs at most once each time [outer] runs: no loop and
/// no function stands between them, [inner] included.
bool _isReachedOnce(Block inner, Block outer) {
  for (var at = inner.parent; at != null && at != outer; at = at.parent) {
    if (at is ForStatement ||
        at is WhileStatement ||
        at is DoStatement ||
        at is FunctionBody) {
      return false;
    }
  }
  return true;
}

/// Whether no local variable that [initializer] reads is written before
/// the inner block of [place] is reached: in [between], in its holder
/// outside of it, or by a closure of the function.
bool _isSettledUntil(
  Expression? initializer,
  List<Statement> between,
  ({Statement holder, Block inner}) place,
) {
  if (initializer == null) return true;
  final read = localsMentionedIn(initializer);
  if (read.isEmpty) return true;
  final body = enclosingBodyOf(initializer);
  if (body == null || read.any((local) => isCapturedIn(body, local))) {
    return false;
  }
  final written = {
    for (final statement in between) ...localsWrittenIn(statement),
    ..._writtenOutside(place.holder, place.inner),
  };
  return !read.any(written.contains);
}

/// The local variables that [holder] writes outside of [inner].
Set<Element> _writtenOutside(Statement holder, Block inner) {
  final written = <Element>{};
  holder.accept(_WritesOutside(inner, written));
  return written;
}

/// The names that [initializer] reads, or none where there is none.
Set<String> _namesIn(Expression? initializer) {
  if (initializer == null) return const {};
  final names = <String>{};
  initializer.accept(_Names(names));
  return names;
}

/// Whether [block] declares anything named one of [names], at any depth.
bool _declaresAny(Block block, Set<String> names) {
  final declared = <String>{};
  block.accept(_Declarations(declared));
  return declared.any(names.contains);
}

/// Collects the names that refer to one element.
final class _Uses extends RecursiveAstVisitor<void> {
  _Uses(this._element, this._uses);

  final Element _element;
  final List<SimpleIdentifier> _uses;

  @override
  void visitSimpleIdentifier(SimpleIdentifier node) {
    if (node.element?.baseElement == _element) _uses.add(node);
  }
}

/// Collects the local variables written outside of one block.
final class _WritesOutside extends RecursiveAstVisitor<void> {
  _WritesOutside(this._skipped, this._written);

  final Block _skipped;
  final Set<Element> _written;

  @override
  void visitBlock(Block node) {
    if (node != _skipped) super.visitBlock(node);
  }

  @override
  void visitAssignmentExpression(AssignmentExpression node) {
    _written.addAll(localsWrittenIn(node));
    super.visitAssignmentExpression(node);
  }

  @override
  void visitPostfixExpression(PostfixExpression node) {
    _written.addAll(localsWrittenIn(node));
    super.visitPostfixExpression(node);
  }

  @override
  void visitPrefixExpression(PrefixExpression node) {
    _written.addAll(localsWrittenIn(node));
    super.visitPrefixExpression(node);
  }
}

/// Collects every simple name of an expression.
final class _Names extends RecursiveAstVisitor<void> {
  _Names(this._names);

  final Set<String> _names;

  @override
  void visitSimpleIdentifier(SimpleIdentifier node) => _names.add(node.name);
}

/// Collects the names of the variables, parameters and functions that a
/// stretch of code declares.
final class _Declarations extends RecursiveAstVisitor<void> {
  _Declarations(this._declared);

  final Set<String> _declared;

  @override
  void visitVariableDeclaration(VariableDeclaration node) {
    _declared.add(node.name.lexeme);
    super.visitVariableDeclaration(node);
  }

  @override
  void visitDeclaredVariablePattern(DeclaredVariablePattern node) {
    _declared.add(node.name.lexeme);
    super.visitDeclaredVariablePattern(node);
  }

  @override
  void visitDeclaredIdentifier(DeclaredIdentifier node) {
    _declared.add(node.name.lexeme);
    super.visitDeclaredIdentifier(node);
  }

  @override
  void visitFunctionDeclaration(FunctionDeclaration node) {
    _declared.add(node.name.lexeme);
    super.visitFunctionDeclaration(node);
  }

  @override
  void visitFormalParameterList(FormalParameterList node) {
    for (final parameter in node.parameters) {
      if (parameter.name case final name?) _declared.add(name.lexeme);
    }
    super.visitFormalParameterList(node);
  }

  @override
  void visitCatchClauseParameter(CatchClauseParameter node) {
    _declared.add(node.name.lexeme);
    super.visitCatchClauseParameter(node);
  }
}
