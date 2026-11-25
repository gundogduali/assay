import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/token.dart';
import 'package:analyzer/dart/ast/visitor.dart';
import 'package:analyzer/dart/element/element.dart';
import 'package:analyzer/dart/element/type.dart';
import 'package:analyzer/dart/element/type_system.dart';

/// The return type of [node], where it is a function or a method whose
/// return type is written nullable, with its `?`, while no way out of its
/// body gives null; `null` where it is anything else.
///
/// The return type is `T?`, or, for a function marked `async`, a
/// `Future<T?>` or a `FutureOr<T?>`; a generator, a getter, a setter, an
/// operator and a declaration that is abstract or external are not judged.
/// Each way out gives a value whose type cannot be null: the expression of
/// an expression body, and the value of every `return` of a block body,
/// outside its closures, where the block cannot reach its end, which would
/// give null. A block reaches its end unless one of its statements always
/// leaves: a `return`, a `throw` or a `rethrow`, an `if` whose two branches
/// always leave, or a `try` whose body and catch clauses always leave, or
/// whose `finally` does. Any other statement, a `switch` among them, is
/// taken to let the block reach its end.
TypeAnnotation? nonNullReturnTypeOf(Declaration node, TypeSystem typeSystem) {
  final (returnType, body) = switch (node) {
    FunctionDeclaration(
      isGetter: false,
      isSetter: false,
      externalKeyword: null,
      :final returnType,
      :final functionExpression,
    ) =>
      (returnType, functionExpression.body),
    MethodDeclaration(
      isGetter: false,
      isSetter: false,
      isOperator: false,
      externalKeyword: null,
      :final returnType,
      :final body,
    ) =>
      (returnType, body),
    _ => (null, null),
  };
  if (returnType == null ||
      body == null ||
      body.isGenerator ||
      !_isWrittenNullable(returnType, isAsynchronous: body.isAsynchronous)) {
    return null;
  }
  final values = _valuesGivenBy(body);
  if (values == null || values.isEmpty) return null;
  final givesNoNull = values.every((value) {
    final type = value.staticType;
    if (type == null) return false;
    final given = body.isAsynchronous ? typeSystem.flatten(type) : type;
    return typeSystem.isNonNullable(given);
  });
  return givesNoNull ? returnType : null;
}

/// Whether [returnType] is written nullable: `T?`, or for an asynchronous
/// body a `Future<T?>` or a `FutureOr<T?>`.
bool _isWrittenNullable(
  TypeAnnotation returnType, {
  required bool isAsynchronous,
}) {
  if (!isAsynchronous) return returnType.question != null;
  if (returnType case NamedType(
    :final name,
    question: null,
    typeArguments: TypeArgumentList(arguments: [final value]),
  ) when name.lexeme == 'Future' || name.lexeme == 'FutureOr') {
    return value.question != null;
  }
  return false;
}

/// The expressions whose values [body] gives on its ways out, or `null`
/// where one of its ways out gives null or may: a `return` without a value,
/// or the end of a block that can be reached.
List<Expression>? _valuesGivenBy(FunctionBody body) {
  switch (body) {
    case ExpressionFunctionBody(:final expression):
      return [expression];
    case BlockFunctionBody(:final block):
      if (!_alwaysLeaves(block)) return null;
      final returns = <ReturnStatement>[];
      block.accept(_Returns(returns));
      final values = [for (final found in returns) ?found.expression];
      return values.length == returns.length ? values : null;
    default:
      return null;
  }
}

/// Whether [statement] always leaves the code it stands in, so that what
/// follows it is never reached.
bool _alwaysLeaves(Statement statement) => switch (statement) {
  ReturnStatement() => true,
  ExpressionStatement(:final expression) =>
    expression is ThrowExpression || expression is RethrowExpression,
  Block(:final statements) => statements.any(_alwaysLeaves),
  IfStatement(:final thenStatement, elseStatement: final otherwise?) =>
    _alwaysLeaves(thenStatement) && _alwaysLeaves(otherwise),
  final TryStatement attempt => _tryAlwaysLeaves(attempt),
  _ => false,
};

/// Whether [attempt] always leaves: its body and every catch clause do, or
/// its `finally` does.
bool _tryAlwaysLeaves(TryStatement attempt) {
  final finallyBlock = attempt.finallyBlock;
  if (finallyBlock != null && _alwaysLeaves(finallyBlock)) return true;
  return _alwaysLeaves(attempt.body) &&
      attempt.catchClauses.every((clause) => _alwaysLeaves(clause.body));
}

/// Collects the returns of a body outside of the closures in it.
final class _Returns extends RecursiveAstVisitor<void> {
  _Returns(this._found);

  final List<ReturnStatement> _found;

  @override
  void visitReturnStatement(ReturnStatement node) => _found.add(node);

  @override
  void visitFunctionExpression(FunctionExpression node) {}
}

/// Whether a call leaves [parameter] out by convention, whatever it is
/// for: a super parameter, which hands on a parameter of the superclass's
/// constructor, and a key of a Flutter widget, which the constructor of a
/// widget takes whether a call passes one or not.
bool isLeftOutByConvention(FormalParameter parameter) {
  if (parameter is SuperFormalParameter) return true;
  final type = parameter.declaredFragment?.element.type;
  return type is InterfaceType && _isFlutterKey(type.element);
}

/// Whether [element] is the `Key` of Flutter or a class that extends it.
bool _isFlutterKey(InterfaceElement element) =>
    [
      element,
      for (final supertype in element.allSupertypes) supertype.element,
    ].any(
      (type) =>
          type.name == 'Key' &&
          type.library.uri.isScheme('package') &&
          type.library.uri.pathSegments.firstOrNull == 'flutter',
    );

/// Whether [unit] says that a generator wrote it: a comment before its
/// first token marks it as generated code, as `// GENERATED CODE - DO NOT
/// MODIFY BY HAND` of the generators of the build system does, or as
/// `DO NOT EDIT` and `@generated` do.
bool isMarkedGenerated(CompilationUnit unit) {
  for (
    Token? comment = unit.beginToken.precedingComments;
    comment != null;
    comment = comment.next
  ) {
    if (_generatedMarks.any(comment.lexeme.contains)) return true;
  }
  return false;
}

/// What the comment of a generated file says.
const _generatedMarks = ['GENERATED CODE', 'DO NOT EDIT', '@generated'];
