/// Whether a stream that a class listens to may end by itself, or with
/// something the class keeps or ends, so that a subscription to it that
/// nothing holds still stops.
library;

import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/visitor.dart';
import 'package:analyzer/dart/element/element.dart';
import 'package:analyzer/dart/element/type.dart';
import 'package:assay/src/rules/owned_resources.dart';
import 'package:assay/src/rules/resource_types.dart';

/// The constructors and methods that give a stream that ends by itself.
const _endingStreams = {
  'value',
  'fromIterable',
  'fromFuture',
  'fromFutures',
  'empty',
  'error',
  'asStream',
  'take',
};

/// The names of methods, besides those that say release, with which a
/// class ends what it holds.
const _endingMethods = {'stop', 'kill', 'terminate', 'shutdown'};

/// Whether [stream] ends by itself: it is made from values or a future, or
/// is cut short.
bool endsByItself(Expression stream) => switch (stream.unParenthesized) {
  MethodInvocation(:final methodName) => _endingStreams.contains(
    methodName.name,
  ),
  InstanceCreationExpression(:final constructorName) => _endingStreams.contains(
    constructorName.name?.name,
  ),
  _ => false,
};

/// The fields that the class [node] may end: those on which it calls a
/// method whose name says release, and those that a method of its own
/// whose name says release or stop names.
Set<FieldElement> endedFieldsOf(ClassDeclaration node) {
  final ended = <FieldElement>{};
  node.accept(_EndedFields(ended));
  return ended;
}

/// Whether [stream] reads something that may end it, or that the code
/// keeps where it may be ended: a field among [ended]; a local variable or
/// a parameter that the function names outside the statement of the
/// `listen`, or one whose value reads such a thing; or an object of a
/// class of `dart:io`.
bool isKeptOrEnded(Expression stream, {required Set<FieldElement> ended}) {
  final statement = stream.thisOrAncestorOfType<Statement>();
  final body = stream.thisOrAncestorOfType<FunctionBody>();
  if (statement == null || body == null) return true;
  final finder = _Ends(ended, statement: statement, body: body);
  stream.accept(finder);
  return finder.found;
}

/// Finds a name or a value in a stream that may end it.
final class _Ends extends RecursiveAstVisitor<void> {
  _Ends(this._ended, {required this.statement, required this.body});

  final Set<FieldElement> _ended;
  final Statement statement;
  final FunctionBody body;

  bool found = false;

  /// The locals whose values were looked into, so that each is once.
  final Set<Element> _seen = {};

  @override
  void visitSimpleIdentifier(SimpleIdentifier node) {
    final field = fieldOf(node);
    final element = node.element;
    if ((field != null && _ended.contains(field)) || _isOfDartIo(node)) {
      found = true;
    } else if (element is LocalVariableElement) {
      _judgeLocal(element);
    } else if (element is FormalParameterElement) {
      _judgeLocal(element);
    }
    super.visitSimpleIdentifier(node);
  }

  @override
  void visitMethodInvocation(MethodInvocation node) {
    if (_isOfDartIo(node.realTarget)) found = true;
    super.visitMethodInvocation(node);
  }

  void _judgeLocal(Element local) {
    if (!_seen.add(local)) return;
    final uses = _Uses(local, outside: statement);
    body.accept(uses);
    if (uses.elsewhere) {
      found = true;
      return;
    }
    uses.initializer?.accept(this);
  }

  static bool _isOfDartIo(Expression? expression) {
    final type = expression?.staticType;
    return type is InterfaceType &&
        type.element.library.uri.toString() == 'dart:io';
  }
}

/// Finds the uses of one local outside one statement, and its value.
final class _Uses extends RecursiveAstVisitor<void> {
  _Uses(this._local, {required this.outside});

  final Element _local;
  final Statement outside;

  /// Whether the local is named outside [outside].
  bool elsewhere = false;

  /// The value the local is declared with, if it is declared in the body.
  Expression? initializer;

  @override
  void visitVariableDeclaration(VariableDeclaration node) {
    if (node.declaredFragment?.element == _local) {
      initializer = node.initializer;
    }
    super.visitVariableDeclaration(node);
  }

  @override
  void visitSimpleIdentifier(SimpleIdentifier node) {
    if (node.element == _local &&
        (node.offset < outside.offset || node.end > outside.end)) {
      elsewhere = true;
    }
  }
}

/// Collects the fields a class may end.
final class _EndedFields extends RecursiveAstVisitor<void> {
  _EndedFields(this._ended);

  final Set<FieldElement> _ended;

  @override
  void visitMethodInvocation(MethodInvocation node) {
    final field = fieldOf(node.realTarget);
    if (field != null && _saysEnd(node.methodName.name)) _ended.add(field);
    super.visitMethodInvocation(node);
  }

  @override
  void visitMethodDeclaration(MethodDeclaration node) {
    if (_saysEnd(node.name.lexeme)) node.body.accept(_NamedFields(_ended));
    super.visitMethodDeclaration(node);
  }

  static bool _saysEnd(String name) =>
      ResourceTypes.saysRelease(name) || _endingMethods.contains(name);
}

/// Collects each field named in what it visits.
final class _NamedFields extends RecursiveAstVisitor<void> {
  _NamedFields(this._fields);

  final Set<FieldElement> _fields;

  @override
  void visitSimpleIdentifier(SimpleIdentifier node) {
    final field = fieldOf(node);
    if (field != null) _fields.add(field);
  }
}
