/// What the rules of security read around a value: the name it is bound
/// to; and around a string literal, the header it is the value of and
/// whether it is the material of a key.
library;

import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/visitor.dart';
import 'package:assay/src/rules/credential_names.dart';
import 'package:assay/src/rules/credential_shapes.dart';
import 'package:assay/src/rules/package_members.dart';

/// What a literal holds and the name it is bound to, if any: `a password`
/// bound to `adminPassword`.
typedef FoundSecret = ({String kind, String? boundTo});

/// The secret that [literal], whose text is [value], holds where it is
/// bound to a name or is the value of a header: a secret-like value bound
/// to a credential name, as the initializer of a variable, a field or a
/// variable at the top level, the right side of an assignment, a named
/// argument, the default value of a parameter or the value of a map entry
/// or an index under a key of string; or the value of an `Authorization`
/// or a `Proxy-Authorization` header, in any case, of the form `Bearer` or
/// `Basic` and a secret-like value. `null` where it holds none of those.
FoundSecret? boundSecretOf(StringLiteral literal, String value) {
  final name = boundNameOf(literal);
  if (name == null) return null;
  if (_authorizationHeaders.contains(name.toLowerCase())) {
    final match = _authorization.firstMatch(value);
    final kind = _authorizationKinds[match?[1]?.toLowerCase()];
    final token = match?[2];
    return kind != null &&
            token != null &&
            looksLikeSecretValue(token, name: name)
        ? (kind: kind, boundTo: name)
        : null;
  }
  final kind = credentialKindOf(name);
  return kind != null && looksLikeSecretValue(value, name: name)
      ? (kind: kind, boundTo: name)
      : null;
}

const _authorizationHeaders = {'authorization', 'proxy-authorization'};
final _authorization = RegExp(r'^(Bearer|Basic) +(\S+)$', caseSensitive: false);
const _authorizationKinds = {
  'bearer': 'a bearer token',
  'basic': 'the credentials of a basic authorization',
};

/// The name that [value] is bound to, through parentheses: of the variable,
/// the field or the variable at the top level it initializes, of what an
/// assignment of it writes (an index under a key of string by the key), of
/// the named argument or the parameter whose default value it is, or the
/// key of string of the map entry whose value it is; `null` where it is
/// bound to none.
String? boundNameOf(Expression value) {
  AstNode node = value;
  var parent = value.parent;
  while (parent is ParenthesizedExpression) {
    node = parent;
    parent = parent.parent;
  }
  return switch (parent) {
    VariableDeclaration(:final name, :final initializer)
        when initializer == node =>
      name.lexeme,
    AssignmentExpression(:final leftHandSide, :final rightHandSide)
        when rightHandSide == node =>
      _nameOfTarget(leftHandSide),
    NamedArgument(:final name, :final argumentExpression)
        when argumentExpression == node =>
      name.lexeme,
    MapLiteralEntry(:final key, :final value) when value == node => _keyText(
      key,
    ),
    FormalParameterDefaultClause(
      :final value,
      parent: FormalParameter(:final name?),
    )
        when value == node =>
      name.lexeme,
    _ => null,
  };
}

/// A value that code binds to a name, as [boundNameOf] reads it.
typedef Binding = ({String name, Expression value});

/// Each value that [node] binds to a name, as [boundNameOf] reads it, in
/// the order of the source: closures inside it included.
List<Binding> bindingsIn(AstNode node) {
  final bindings = _Bindings();
  node.accept(bindings);
  return bindings.found;
}

/// Collects the values bound to names.
final class _Bindings extends GeneralizingAstVisitor<void> {
  final List<Binding> found = [];

  @override
  void visitExpression(Expression node) {
    final name = switch (node.parent) {
      VariableDeclaration() ||
      AssignmentExpression() ||
      NamedArgument() ||
      MapLiteralEntry() => boundNameOf(node),
      _ => null,
    };
    if (name != null) found.add((name: name, value: node));
    super.visitExpression(node);
  }
}

/// The name of what [target], the left side of an assignment, writes.
String? _nameOfTarget(Expression target) => switch (target) {
  SimpleIdentifier(:final name) => name,
  PrefixedIdentifier(:final identifier) => identifier.name,
  PropertyAccess(:final propertyName) => propertyName.name,
  IndexExpression(:final index) => _keyText(index),
  _ => null,
};

/// The text of [key] where it is a string literal without interpolation.
String? _keyText(Expression key) => switch (key.unParenthesized) {
  final StringLiteral literal => literal.stringValue,
  _ => null,
};

/// What key material [node] writes into the source, and where, where it
/// is the text or the bytes of a key: the text of `Key.fromUtf8`,
/// `Key.fromBase64` or `Key.fromBase16` of package:encrypt, at the text; a
/// key of zeros, `Key.allZerosOfLength(n)`, at the creation; or the key of
/// an `Hmac` of package:crypto that is a list of literal numbers,
/// `utf8.encode` of a literal or the `codeUnits` of one, at the key.
/// `null` where [node] is none of those: `Key.fromLength(n)` makes a
/// random key, as `Key.fromSecureRandom(n)` does.
({String kind, AstNode at})? keyMaterialOf(AstNode node) {
  if (node is StringLiteral) {
    return switch (node.parent) {
      ArgumentList(parent: final InstanceCreationExpression creation)
          when _key.isMadeBy(creation, _textConstructors) &&
              positionalArgument(creation.argumentList, 0) == node =>
        (kind: _encryptionKey, at: node),
      _ => null,
    };
  }
  if (node is! InstanceCreationExpression) return null;
  if (_key.isMadeBy(node, _zeroConstructors)) {
    return (kind: _zeroKey, at: node);
  }
  final key = _hmac.isMadeBy(node, const {'new'})
      ? positionalArgument(node.argumentList, 1)
      : null;
  return key != null && _isLiteralBytes(key) ? (kind: _hmacKey, at: key) : null;
}

const _key = KnownClass('encrypt', 'Key');
const _textConstructors = {'fromUtf8', 'fromBase64', 'fromBase16'};
const _zeroConstructors = {'allZerosOfLength'};
const _hmac = KnownClass('crypto', 'Hmac');
const _utf8 = KnownClass('dart:convert', 'Utf8Codec');
const _encryptionKey = 'an encryption key';
const _zeroKey = 'an encryption key of zeros';
const _hmacKey = 'the key of an HMAC';

/// Whether [bytes] are bytes written as literals: a list of numbers, the
/// UTF-8 of a literal or its code units.
bool _isLiteralBytes(Expression bytes) => switch (bytes.unParenthesized) {
  ListLiteral(:final elements) =>
    elements.isNotEmpty &&
        elements.every((element) => element is IntegerLiteral),
  MethodInvocation(:final methodName, :final argumentList) =>
    _utf8.hasMember(methodName.element, const {'encode'}) &&
        positionalArgument(argumentList, 0) is SimpleStringLiteral,
  PropertyAccess(:final target, :final propertyName) =>
    propertyName.name == 'codeUnits' && target is SimpleStringLiteral,
  _ => false,
};
