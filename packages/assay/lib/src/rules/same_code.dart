import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/token.dart';
import 'package:analyzer/dart/ast/visitor.dart';
import 'package:analyzer/dart/element/element.dart';

/// Whether the code [a] and the code [b] are the same: they hold the same
/// tokens in the same order, and every name and every operator in them
/// means the same declaration in both.
///
/// Whitespace and comments are no tokens, so they take no part; a pair of
/// parentheses, the kind of a quote or another literal makes two stretches
/// differ. What each stretch declares for itself, a variable, a parameter or
/// a local function, is the same when it is declared at the same place in
/// both.
///
/// The same code need not give the same value twice: whether it does is
/// asked of the code separately.
bool sameCode(AstNode a, AstNode b) =>
    sameTokensBetween(a.beginToken, a.endToken, b.beginToken, b.endToken) &&
    _Meanings.of(a).areThoseOf(_Meanings.of(b));

/// Whether the tokens from [firstA] to [lastA] are, one by one, the tokens
/// from [firstB] to [lastB]. Comments are no tokens of the stream and so
/// take no part.
bool sameTokensBetween(Token firstA, Token lastA, Token firstB, Token lastB) {
  Token? a = firstA;
  Token? b = firstB;
  while (a != null && b != null) {
    if (a.type != b.type || a.lexeme != b.lexeme) return false;
    final endOfA = identical(a, lastA);
    final endOfB = identical(b, lastB);
    if (endOfA || endOfB) return endOfA && endOfB;
    a = a.next;
    b = b.next;
  }
  return false;
}

/// Whether [pattern] declares a variable, anywhere inside it.
bool patternDeclaresVariable(DartPattern pattern) {
  final finder = _DeclaredVariableFinder();
  pattern.accept(finder);
  return finder.found;
}

/// What the names and the operators of one stretch of code mean, in source order.
///
/// A name means the declaration it resolves to, with two exceptions that
/// make two stretches of the same tokens agree where they do the same. What a
/// stretch declares for itself, a variable, a parameter or a function, is
/// meant by where in the stretch it is declared. And a member that an object
/// has is meant by its name: which declaration of it runs is decided by the
/// object and not by the type the stretch knows it under, so `toString()` on
/// a variable is the same call whether the variable was tested to be an
/// `int` or not. A member of an extension or of an extension type is chosen
/// by that type, and is meant by its declaration.
final class _Meanings extends UnifyingAstVisitor<void> {
  _Meanings._(this._code);

  /// Reads what the names and the operators of [code] mean.
  factory _Meanings.of(AstNode code) {
    final meanings = _Meanings._(code);
    code.accept(meanings);
    return meanings;
  }

  final AstNode _code;

  final List<Object?> _meanings = [];

  /// Whether these are the meanings of [other], code of the same tokens.
  bool areThoseOf(_Meanings other) {
    if (_meanings.length != other._meanings.length) return false;
    for (var index = 0; index < _meanings.length; index++) {
      if (_meanings[index] != other._meanings[index]) return false;
    }
    return true;
  }

  @override
  void visitNode(AstNode node) {
    if (node is SimpleIdentifier) {
      _meanings.add(_meaningOf(node.element?.baseElement));
    } else if (node is MethodReferenceExpression) {
      _meanings.add(_meaningOf(node.element?.baseElement));
    }
    super.visitNode(node);
  }

  Object? _meaningOf(Element? element) {
    final offset = element is LocalElement
        ? element.firstFragment.nameOffset
        : null;
    if (offset != null && offset >= _code.offset && offset < _code.end) {
      return offset - _code.offset;
    }
    return _isChosenByTheObject(element) ? (member: element?.name) : element;
  }

  /// Whether [element] is a member that an object of a class, a mixin or an
  /// enum has, so that the object decides which declaration of it runs.
  static bool _isChosenByTheObject(Element? element) {
    final isOfAnObject = switch (element) {
      MethodElement(:final isStatic) ||
      PropertyAccessorElement(:final isStatic) => !isStatic,
      _ => false,
    };
    final holder = element?.enclosingElement;
    return isOfAnObject &&
        (holder is ClassElement ||
            holder is MixinElement ||
            holder is EnumElement);
  }
}

/// Finds out whether a pattern declares a variable.
final class _DeclaredVariableFinder extends RecursiveAstVisitor<void> {
  /// Whether the pattern declares at least one variable.
  bool found = false;

  @override
  void visitDeclaredVariablePattern(DeclaredVariablePattern node) {
    found = true;
  }
}
