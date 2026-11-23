/// Where the fix of `dispose_owned_resources` puts the release calls in a
/// `State`, and how it writes them there.
library;

import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/visitor.dart';
import 'package:analyzer/dart/element/element.dart';
import 'package:assay/src/rules/owned_resources.dart';
import 'package:assay/src/rules/source_lines.dart';

/// The place in a `State` where the release calls go: one offset in the
/// text of the file, and the text inserted there for the calls.
final class DisposePlace {
  DisposePlace._(
    this.offset,
    this._textFor, {
    Set<String> declaredNames = const {},
    Set<Element> writtenFields = const {},
  }) : _declaredNames = declaredNames,
       _writtenFields = writtenFields;

  /// Where the text is inserted.
  final int offset;

  final String Function(List<String> statements) _textFor;

  /// The names that the existing `dispose` declares in its body.
  final Set<String> _declaredNames;

  /// The fields that the existing `dispose` assigns in its body.
  final Set<Element> _writtenFields;

  /// The text inserted at [offset] for [statements], each a whole statement
  /// such as `_controller.dispose();`, in their order.
  String textFor(List<String> statements) => _textFor(statements);

  /// Whether a release of [resource] written at this place would not be
  /// the release of the field: a name that the existing `dispose` declares
  /// hides the field there, or `dispose` assigns the field, which the
  /// release may then come after.
  bool hides(OwnedResource resource) =>
      _declaredNames.contains(resource.declaration.name.lexeme) ||
      _writtenFields.contains(resource.field);
}

/// The place in the class [node], whose file has the text [text], where the
/// fix puts the release calls; `null` where there is none.
///
/// Where the class declares `dispose`, the calls go into its body, on lines
/// of their own before the statement that calls `super.dispose()`, with its
/// indentation: above the comments that stand on lines of their own before
/// it. Where that `dispose` calls no `super.dispose()`, they go after its
/// last statement, or before it where it is a `return`. There is no place
/// where `dispose` is written as an expression, is asynchronous or a
/// generator, or has no statement and no `super.dispose()` call, and where
/// a member of the class named `dispose` is no method.
///
/// Where the class declares no `dispose`, the fix adds one, which releases
/// the resources and then calls `super.dispose()`: after the last of the
/// methods of the life cycle of a `State` that come before `dispose`,
/// `initState`, `didChangeDependencies`, `didUpdateWidget`, `reassemble`,
/// `activate` and `deactivate`, where the class declares one of them, and
/// after its last field or constructor otherwise; with the indentation of
/// the members of the class, and a blank line around it, apart from
/// comments that stand apart from what follows them, see
/// [_blankLineBefore].
DisposePlace? disposePlaceIn(ClassDeclaration node, String text) {
  final named = [
    for (final member in node.body.members)
      if (_nameOf(member) == disposeName) member,
  ];
  if (named.isEmpty) return _newDisposeIn(node, text);
  if (named case [
    final MethodDeclaration dispose,
  ] when isDisposeMethod(dispose)) {
    return _inDispose(dispose, text);
  }
  return null;
}

String? _nameOf(ClassMember member) => switch (member) {
  MethodDeclaration(:final name) => name.lexeme,
  FieldDeclaration(:final fields) =>
    fields.variables.any((each) => each.name.lexeme == disposeName)
        ? disposeName
        : null,
  _ => null,
};

DisposePlace? _inDispose(MethodDeclaration dispose, String text) {
  final body = dispose.body;
  if (body is! BlockFunctionBody || body.isAsynchronous || body.isGenerator) {
    return null;
  }
  final declarations = _BodyDeclarations();
  body.block.accept(declarations);
  final statements = body.block.statements;
  final superCall = statements.where(_callsSuperDispose).firstOrNull;
  final (offset, textFor) = switch ((superCall, statements.lastOrNull)) {
    (final Statement call, _) => _before(call, text),
    (null, final ReturnStatement last) => _before(last, text),
    (null, final Statement last) => _after(last, text),
    (null, null) => (null, null),
  };
  if (offset == null || textFor == null) return null;
  return DisposePlace._(
    offset,
    textFor,
    declaredNames: declarations.names,
    writtenFields: declarations.writtenFields,
  );
}

typedef _Insertion = (int?, String Function(List<String>)?);

/// Before [statement]: on lines of their own above it and the comments on
/// lines of their own before it, where it begins its line, and on its line
/// directly before it otherwise.
_Insertion _before(Statement statement, String text) {
  final indentation = indentationAt(text, statement.offset);
  if (indentation == null) {
    return (statement.offset, (statements) => '${statements.join(' ')} ');
  }
  final lineBreak = lineBreakOf(text);
  final at = ownLineCommentsStartOf(statement, text) ?? statement.offset;
  return (
    lineStartAt(text, at),
    (statements) =>
        [for (final each in statements) '$indentation$each$lineBreak'].join(),
  );
}

/// After [statement]: on lines of their own below it, where it begins its
/// line and ends it, and on its line directly after it otherwise.
_Insertion _after(Statement statement, String text) {
  final indentation = indentationAt(text, statement.offset);
  if (indentation == null || !endsItsLine(text, statement.end)) {
    return (statement.end, (statements) => ' ${statements.join(' ')}');
  }
  final lineBreak = lineBreakOf(text);
  return (
    lineEndAt(text, statement.end),
    (statements) =>
        [for (final each in statements) '$lineBreak$indentation$each'].join(),
  );
}

/// Whether [statement] calls `super.dispose()`, outside the functions it
/// declares.
bool _callsSuperDispose(Statement statement) {
  final finder = _SuperDisposeFinder();
  statement.accept(finder);
  return finder.found;
}

DisposePlace? _newDisposeIn(ClassDeclaration node, String text) {
  final members = node.body.members;
  final anchor =
      members.where(_isLifeCycleBeforeDispose).lastOrNull ??
      members
          .where(
            (member) =>
                member is FieldDeclaration || member is ConstructorDeclaration,
          )
          .lastOrNull;
  if (anchor == null || !endsItsLine(text, anchor.end)) return null;
  final indentation = indentationAt(
    text,
    anchor.firstTokenAfterCommentAndMetadata.offset,
  );
  if (indentation == null) return null;
  final step = _indentationStep(node, indentation, text);
  final lineBreak = lineBreakOf(text);
  final lineEnd = lineEndAt(text, anchor.end);
  final blankAfter = _blankLineBefore(text, lineEnd + lineBreak.length)
      ? ''
      : lineBreak;
  return DisposePlace._(lineEnd, (statements) {
    final inner = '$indentation$step';
    return [
      '$lineBreak$lineBreak$indentation@override$lineBreak',
      '${indentation}void $disposeName() {$lineBreak',
      for (final each in [...statements, 'super.$disposeName();'])
        '$inner$each$lineBreak',
      '$indentation}$blankAfter',
    ].join();
  });
}

/// Whether what follows the new `dispose`, from [start] on in [text], is
/// apart from it already: a blank line, the end of the class or the end of
/// the text comes first, also behind end-of-line comments on lines of their
/// own. Such comments stand apart from what follows them, so the `dispose`
/// gets no blank line before them: where the same run of `assay fix`
/// deletes them as commented-out code, the blank line after them is the
/// one that stays, as it is when the editor applies the two fixes one after
/// the other.
bool _blankLineBefore(String text, int start) {
  for (var at = start; at < text.length;) {
    final end = lineEndAt(text, at);
    final line = text.substring(at, end).trim();
    if (!line.startsWith('//')) return line.isEmpty || line.startsWith('}');
    at = _nextLineStart(text, end);
  }
  return true;
}

/// Where the line after the line that ends at [lineEnd] of [text] starts,
/// or the end of [text] where that line is its last.
int _nextLineStart(String text, int lineEnd) {
  final lineFeed = text.indexOf('\n', lineEnd);
  return lineFeed < 0 ? text.length : lineFeed + 1;
}

/// The indentation that a statement of a method of [node] has beyond the
/// method, whose members are indented by [indentation]: as far as the
/// members are beyond the class, two spaces where they are not.
String _indentationStep(
  ClassDeclaration node,
  String indentation,
  String text,
) {
  final start = text.substring(
    lineStartAt(text, node.offset),
    node.firstTokenAfterCommentAndMetadata.offset,
  );
  final ofClass = start.substring(0, start.length - start.trimLeft().length);
  return indentation.length > ofClass.length && indentation.startsWith(ofClass)
      ? indentation.substring(ofClass.length)
      : '  ';
}

bool _isLifeCycleBeforeDispose(ClassMember member) =>
    member is MethodDeclaration &&
    !member.isStatic &&
    !member.isGetter &&
    !member.isSetter &&
    _lifeCycleBeforeDispose.contains(member.name.lexeme);

const _lifeCycleBeforeDispose = {
  'initState',
  'didChangeDependencies',
  'didUpdateWidget',
  'reassemble',
  'activate',
  'deactivate',
};

/// Finds a call of `super.dispose()` outside the functions a node declares.
final class _SuperDisposeFinder extends RecursiveAstVisitor<void> {
  bool found = false;

  @override
  void visitMethodInvocation(MethodInvocation node) {
    if (node.target is SuperExpression && node.methodName.name == disposeName) {
      found = true;
    }
    super.visitMethodInvocation(node);
  }

  @override
  void visitFunctionExpression(FunctionExpression node) {}
}

/// Collects the names that a body declares, in any of its scopes, and the
/// fields that it assigns.
final class _BodyDeclarations extends RecursiveAstVisitor<void> {
  final Set<String> names = {};
  final Set<Element> writtenFields = {};

  @override
  void visitVariableDeclaration(VariableDeclaration node) {
    names.add(node.name.lexeme);
    super.visitVariableDeclaration(node);
  }

  @override
  void visitDeclaredIdentifier(DeclaredIdentifier node) {
    names.add(node.name.lexeme);
    super.visitDeclaredIdentifier(node);
  }

  @override
  void visitDeclaredVariablePattern(DeclaredVariablePattern node) {
    names.add(node.name.lexeme);
    super.visitDeclaredVariablePattern(node);
  }

  @override
  void visitFunctionDeclaration(FunctionDeclaration node) {
    names.add(node.name.lexeme);
    super.visitFunctionDeclaration(node);
  }

  @override
  void visitRegularFormalParameter(RegularFormalParameter node) {
    if (node.name case final name?) names.add(name.lexeme);
    super.visitRegularFormalParameter(node);
  }

  @override
  void visitCatchClauseParameter(CatchClauseParameter node) {
    names.add(node.name.lexeme);
    super.visitCatchClauseParameter(node);
  }

  @override
  void visitAssignmentExpression(AssignmentExpression node) {
    final written = switch (node.writeElement?.baseElement) {
      final FieldElement field => field,
      PropertyAccessorElement(:final FieldElement variable) => variable,
      _ => null,
    };
    if (written != null) writtenFields.add(written);
    super.visitAssignmentExpression(node);
  }
}
