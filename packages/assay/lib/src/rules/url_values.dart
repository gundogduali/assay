/// What the rules of security read of a URL that code gives: its scheme
/// and its host, where the code writes both.
library;

import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/token.dart';
import 'package:assay/src/rules/package_members.dart';
import 'package:assay/src/rules/variable_values.dart';

/// The scheme and the host of a URL that an expression gives, both in
/// lower case.
final class UrlValue {
  /// Creates the URL of [scheme] to [host].
  const UrlValue({required this.scheme, required this.host});

  /// The scheme of the URL, without `://`: `http`.
  final String scheme;

  /// The host of the URL, without its user information and its port, and
  /// an address of IPv6 in its brackets.
  final String host;

  /// The scheme and the host of the URL that [expression] gives, where it
  /// writes both: or `null` where it gives no URL, or one whose scheme or
  /// whole host it does not write.
  ///
  /// The expression is a text or a `Uri`. A text is a string literal or
  /// adjacent ones, an interpolation or a `+` of texts, whose start holds
  /// the scheme and the whole host: `'http://$host/'` writes no whole host
  /// and `'$base/users'` does where `base` does. A name at the start of an
  /// interpolation or a `+` whose whole value is a scheme and a host writes
  /// the whole host whatever follows it, where the host is complete in it:
  /// a dotted name whose last label begins with a letter, an address of
  /// IPv4 of four numbers or one of IPv6 in brackets, or any host followed
  /// by a port (`'$baseUrl$endpoint'` with `baseUrl` of
  /// `'http://api.shop.com'`); a name of one label, one that ends at a dot
  /// and a part of an address may run on in what follows. A name is
  /// followed to the
  /// value it is given where nothing can give it another one: a constant,
  /// wherever it is declared, and a local variable that is final or that
  /// its function does not write again. A `Uri` is `Uri.parse` or
  /// `Uri.tryParse` of such a text, `Uri.http` or `Uri.https` of a literal
  /// authority, `Uri(scheme: …, host: …)` of two literals, or a local
  /// variable of one of them.
  static UrlValue? of(Expression expression, CompilationUnit unit) =>
      _urlOf(expression, unit, 0);

  /// The whole text that [expression] gives, where it is a text that
  /// [of] reads and that tells all of it: a host written as such.
  static String? wholeTextOf(Expression expression, CompilationUnit unit) {
    final head = _headOf(expression, unit, 0);
    return head != null && head.isWhole ? head.text : null;
  }
}

/// How many names and calls a URL is followed through.
const _deepest = 8;

const _uri = KnownClass('dart:core', 'Uri');

UrlValue? _urlOf(Expression expression, CompilationUnit unit, int depth) {
  if (depth > _deepest) return null;
  final plain = expression.unParenthesized;
  if (plain is MethodInvocation &&
      _uri.hasMember(plain.methodName.element, const {'parse', 'tryParse'})) {
    final text = positionalArgument(plain.argumentList, 0);
    return text == null ? null : _urlOf(text, unit, depth + 1);
  }
  if (plain is InstanceCreationExpression) return _madeUriOf(plain);
  if (_isUri(plain)) {
    final value = initialValueOf(plain, unit);
    return value == null ? null : _urlOf(value, unit, depth + 1);
  }
  final head = _headOf(plain, unit, depth);
  return head == null ? null : _parsed(head);
}

/// The URL of [creation] where it makes a `Uri` of a literal host:
/// `Uri.http` or `Uri.https` of an authority, or `Uri` of a scheme and a
/// host.
UrlValue? _madeUriOf(InstanceCreationExpression creation) {
  final arguments = creation.argumentList;
  if (_uri.isMadeBy(creation, const {'http', 'https'})) {
    final authority = _literalOf(positionalArgument(arguments, 0));
    final host = authority == null ? null : _hostOf(authority);
    final scheme = creation.constructorName.name?.name;
    return host == null || scheme == null
        ? null
        : UrlValue(scheme: scheme, host: host);
  }
  if (!_uri.isMadeBy(creation, const {'new'})) return null;
  final scheme = _literalOf(namedArgument(arguments, 'scheme'));
  final host = _literalOf(namedArgument(arguments, 'host'));
  return scheme == null || host == null || host.isEmpty
      ? null
      : UrlValue(scheme: scheme.toLowerCase(), host: host.toLowerCase());
}

bool _isUri(Expression expression) {
  final type = expression.staticType?.element;
  return type != null && _uri.isIt(type);
}

/// The value of [expression] where it is a string literal without
/// interpolation, or adjacent ones; `null` otherwise.
String? _literalOf(Expression? expression) => switch (expression) {
  SimpleStringLiteral(:final value) => value,
  AdjacentStrings(:final strings)
      when strings.every((string) => string is SimpleStringLiteral) =>
    strings.map((string) => (string as SimpleStringLiteral).value).join(),
  _ => null,
};

/// The start of a text that an expression gives, as far as it is known;
/// whether that is the whole text; and whether that known start is the
/// whole value of a name, which what follows it does not run on.
typedef _Head = ({String text, bool isWhole, bool isName});

/// The start of the text that [expression] gives, as far as literals,
/// constants and local variables that keep their value tell it; `null`
/// where it is no text of those.
_Head? _headOf(Expression expression, CompilationUnit unit, int depth) {
  if (depth > _deepest) return null;
  _Head? next(Expression part) => _headOf(part, unit, depth + 1);
  final plain = expression.unParenthesized;
  if (plain is SimpleStringLiteral) {
    return (text: plain.value, isWhole: true, isName: false);
  }
  final parts = _partsOf(plain, next);
  if (parts != null) return _joined(parts);
  if (plain is! Identifier && plain is! PropertyAccess) return null;
  final value = initialValueOf(plain, unit);
  final head = value == null ? null : next(value);
  return head == null
      ? null
      : (text: head.text, isWhole: head.isWhole, isName: head.isWhole);
}

/// The parts of [text], each read by [next], where it is made of texts one
/// after the other: adjacent literals, an interpolation, or a `+`.
List<_Head? Function()>? _partsOf(
  Expression text,
  _Head? Function(Expression) next,
) => switch (text) {
  AdjacentStrings(:final strings) => [
    for (final string in strings) () => next(string),
  ],
  StringInterpolation(:final elements) => [
    for (final element in elements) () => _headOfElement(element, next),
  ],
  BinaryExpression(:final operator, :final leftOperand, :final rightOperand)
      when operator.type == TokenType.PLUS =>
    [() => next(leftOperand), () => next(rightOperand)],
  _ => null,
};

/// The start of the text of [element], a part of an interpolation, which
/// [next] reads where it is an expression.
_Head? _headOfElement(
  InterpolationElement element,
  _Head? Function(Expression) next,
) => switch (element) {
  InterpolationString(:final value) => (
    text: value,
    isWhole: true,
    isName: false,
  ),
  InterpolationExpression(:final expression) => next(expression),
};

/// The start of the text that [parts] give one after the other: up to
/// the first part that is not known whole. It is the whole value of a name
/// where the parts before that are such a value and empty texts.
_Head? _joined(List<_Head? Function()> parts) {
  final text = StringBuffer();
  var isName = false;
  for (final part in parts) {
    final head = part();
    if (head == null) {
      return text.isEmpty
          ? null
          : (text: '$text', isWhole: false, isName: isName);
    }
    if (head.text.isNotEmpty || !head.isWhole) {
      isName = text.isEmpty && head.isName;
    }
    text.write(head.text);
    if (!head.isWhole) return (text: '$text', isWhole: false, isName: isName);
  }
  return (text: '$text', isWhole: true, isName: isName);
}

/// The scheme and the host of the URL that [head] starts, where it holds
/// both.
UrlValue? _parsed(_Head head) {
  final scheme = _scheme.firstMatch(head.text);
  if (scheme == null) return null;
  final rest = head.text.substring(scheme.end);
  final end = rest.indexOf(_endOfAuthority);
  if (end < 0 && !head.isWhole && !(head.isName && _endsHost(rest))) {
    return null;
  }
  final host = _hostOf(end < 0 ? rest : rest.substring(0, end));
  final name = scheme[1];
  return host == null || name == null
      ? null
      : UrlValue(scheme: name.toLowerCase(), host: host);
}

final _scheme = RegExp(r'^\s*([A-Za-z][A-Za-z0-9+.-]*)://');
final _endOfAuthority = RegExp('[/?#]');

/// Whether [authority], the whole value of a name after its scheme, ends
/// a host that what follows it cannot run on: a host and a port, a dotted
/// name whose last label begins with a letter, an address of IPv4 of four
/// numbers, or one of IPv6 in brackets.
bool _endsHost(String authority) {
  final afterUser = authority.substring(authority.lastIndexOf('@') + 1);
  return _withPort.hasMatch(afterUser) ||
      _dottedName.hasMatch(afterUser) ||
      _wholeIpv4.hasMatch(afterUser) ||
      _bracketed.hasMatch(afterUser);
}

final _withPort = RegExp(r'^(?:\[[^\]]*\]|[^:\[\]]+):[0-9]+$');
final _dottedName = RegExp(r'^(?:[A-Za-z0-9_-]+\.)+[A-Za-z][A-Za-z0-9-]*$');
final _wholeIpv4 = RegExp(r'^[0-9]{1,3}(?:\.[0-9]{1,3}){3}$');
final _bracketed = RegExp(r'^\[[^\]]+\]$');

/// The host of [authority], without user information and port, in lower
/// case; `null` where it has none.
String? _hostOf(String authority) {
  final afterUser = authority.substring(authority.lastIndexOf('@') + 1);
  final String host;
  if (afterUser.startsWith('[')) {
    final close = afterUser.indexOf(']');
    if (close < 0) return null;
    host = afterUser.substring(0, close + 1);
  } else {
    final colon = afterUser.indexOf(':');
    host = colon < 0 ? afterUser : afterUser.substring(0, colon);
  }
  return host.isEmpty ? null : host.toLowerCase();
}
