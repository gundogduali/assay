import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/visitor.dart';
import 'package:analyzer/dart/element/element.dart';
import 'package:assay/src/configuration/configuration.dart' show Preset;
import 'package:assay/src/rule_core/resolved_unit.dart';
import 'package:assay/src/rule_core/rule.dart';
import 'package:assay/src/rule_core/rule_parameters.dart';
import 'package:assay/src/rule_core/security_class.dart';
import 'package:assay/src/rule_core/tier.dart';
import 'package:assay/src/rule_core/violation.dart';
import 'package:assay/src/rules/credential_names.dart';
import 'package:assay/src/rules/debug_only.dart';
import 'package:assay/src/rules/in_function_flow.dart';
import 'package:assay/src/rules/package_members.dart';
import 'package:assay/src/rules/secret_bindings.dart';
import 'package:assay/src/rules/secret_reads.dart';
import 'package:assay/src/rules/test_side.dart';
import 'package:assay/src/rules/variable_values.dart';
import 'package:assay/src/rules/violation_messages.dart';

/// Reports a hash of MD5 or SHA-1 of package:crypto that protects a
/// credential: both are broken for security use, and both are fast, so a
/// leaked hash of a password gives the password up.
///
/// It is a `convert`, a `startChunkedConversion` or a `bind` of `md5` or
/// `sha1` whose input is made from a text or bytes read by a credential
/// name ([secretReadKindOf]): directly, through `utf8.encode` and the other
/// calls of the SDK that make bytes of a text, its `codeUnits`, an
/// interpolation or a `+`; or whose digest goes, by the in-function flow of
/// [InFunctionFlow], to a value bound to a name of a credential or of a
/// signature (`passwordHash`, `hashedPassword`, `tokenDigest`,
/// `signature`), or is returned by a function of such a name
/// (`hashPassword`).
///
/// Silent for a hash of anything else, such as a checksum, the key of a
/// cache, an ETag, the name of a file or the hash of an e-mail address;
/// for an `Hmac` of MD5 or SHA-1, which is still a sound code of
/// authentication; for SHA-2 and the hashes after it; in debug-only code;
/// and on the test side.
///
/// A violation covers the call.
final class WeakHashForSecret extends Rule {
  /// Creates the rule.
  const WeakHashForSecret();

  @override
  String get name => 'weak_hash_for_secret';

  @override
  Tier get tier => Tier.advisory;

  @override
  RuleScope get scope => RuleScope.dart;

  @override
  Preset get lowestPreset => Preset.recommended;

  @override
  SecurityClass get security => _security;

  /// The security class of the rule.
  static const _security = SecurityClass([328, 916], MobileRisk.m10, 5.3);

  @override
  String get message =>
      'MD5 and SHA-1 are broken for security use, and this hash protects a '
      'secret.';

  @override
  String get howToFix =>
      'Use SHA-256 for a fingerprint, HMAC-SHA-256 for a signature, and a '
      'slow password hash (Argon2, bcrypt, PBKDF2) for a password.';

  @override
  List<Violation> violationsIn(ResolvedUnit unit, RuleParameters parameters) {
    if (TestSide.holdsLibraryOf(unit)) return const [];
    final found = <(MethodInvocation, String, String)>[];
    unit.unit.accept(_WeakHashes(found));
    return [
      for (final (call, hash, kind) in found)
        saying(
          violationAt(unit, call),
          message:
              '$hash is broken for security use, and this hash protects '
              '$kind.',
          howToFix: howToFix,
        ),
    ];
  }
}

/// The hashes of package:crypto that are broken, with their names for a
/// message.
const _weakHashes = {'md5': 'MD5', 'sha1': 'SHA-1'};

/// The methods by which a hash hashes.
const _hashing = {'convert', 'startChunkedConversion', 'bind'};

/// The name of the broken hash of package:crypto that [target] reads, for
/// a message, or `null` where it reads none.
String? _weakHashOf(Expression? target) {
  final variable = target == null ? null : variableReadBy(target);
  return variable is! TopLevelVariableElement ||
          !isFromPackage(variable, 'crypto')
      ? null
      : _weakHashes[variable.name];
}

/// The flow into the input of a hash from a text or bytes read by a
/// credential name.
const _fromSecret = InFunctionFlow(_isSecretRead, alsoThrough: _bytesParts);

bool _isSecretRead(Expression expression) =>
    secretReadKindOf(expression, orBytes: true) != null;

/// The parts of [expression] whose text it keeps as bytes: the text whose
/// `codeUnits` it reads, and the parts that a call of the SDK keeps.
Iterable<Expression> _bytesParts(Expression expression) => switch (expression) {
  PrefixedIdentifier(:final prefix, :final identifier)
      when identifier.name == 'codeUnits' =>
    [prefix],
  PropertyAccess(:final target?, :final propertyName)
      when propertyName.name == 'codeUnits' =>
    [target],
  _ => sdkCallParts(expression),
};

/// What [call], a hash, protects, in words for a message: what its input
/// reads, or what its digest is bound to or returned as; `null` where it
/// protects no credential.
String? _protectedBy(MethodInvocation call) {
  final input = call.methodName.name == 'convert'
      ? positionalArgument(call.argumentList, 0)
      : null;
  final source = input == null ? null : _fromSecret.sourceOf(input);
  if (source != null) return secretReadKindOf(source, orBytes: true);
  final fromDigest = InFunctionFlow(
    (expression) => expression == call,
    alsoThrough: sdkCallParts,
  );
  final scope = outermostBodyOf(call) ?? _declarationOf(call);
  for (final (:name, :value) in [
    if (scope != null) ...bindingsIn(scope),
    ..._returnsOfNamedFunction(call),
  ]) {
    final kind = _protectedKindOf(name);
    if (kind != null && fromDigest.reaches(value)) return kind;
  }
  return null;
}

/// The field or the variable at the top level that [node] initializes, or
/// `null` where it initializes none.
AstNode? _declarationOf(AstNode node) =>
    node.thisOrAncestorOfType<VariableDeclaration>();

/// What the function that [node] is in returns, each bound to the name of
/// the function: a function or a method declared with one.
List<Binding> _returnsOfNamedFunction(AstNode node) {
  final declaration = node.thisOrAncestorMatching(
    (ancestor) =>
        ancestor is FunctionDeclaration || ancestor is MethodDeclaration,
  );
  final (name, body) = switch (declaration) {
    FunctionDeclaration(:final name, :final functionExpression) => (
      name,
      functionExpression.body,
    ),
    MethodDeclaration(:final name, :final body) => (name, body),
    _ => (null, null),
  };
  if (name == null || body == null) return const [];
  return [
    for (final value in returnedBy(body)) (name: name.lexeme, value: value),
  ];
}

/// The last words of a name of a digest, after the name of what it
/// protects: `passwordHash`.
const _digestWords = {'hash', 'hashed', 'digest'};

/// What a digest bound to [name] protects, in words for a message: a
/// credential ([credentialKindOf]: `hashedPassword`, and `passwordHash`,
/// `tokenDigest` after their last word) or a signature; `null` for any
/// other name.
String? _protectedKindOf(String name) {
  final words = NameWords.of(name).words;
  if (words.isEmpty) return null;
  if (words.last == 'signature') return 'a signature';
  final protected = _digestWords.contains(words.last)
      ? words.sublist(0, words.length - 1).join('_')
      : name;
  return credentialKindOf(protected);
}

/// Collects each broken hash that protects a credential, with the name of
/// the hash and what it protects.
final class _WeakHashes extends RecursiveAstVisitor<void> {
  _WeakHashes(this._found);

  final List<(MethodInvocation, String, String)> _found;

  @override
  void visitMethodInvocation(MethodInvocation node) {
    final hash = _hashing.contains(node.methodName.name)
        ? _weakHashOf(node.realTarget)
        : null;
    final kind = hash == null ? null : _protectedBy(node);
    if (hash != null && kind != null && !isInDebugOnlyCode(node)) {
      _found.add((node, hash, kind));
    }
    super.visitMethodInvocation(node);
  }
}
