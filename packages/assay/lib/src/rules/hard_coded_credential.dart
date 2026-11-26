import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/visitor.dart';
import 'package:assay/src/configuration/configuration.dart' show Preset;
import 'package:assay/src/rule_core/resolved_unit.dart';
import 'package:assay/src/rule_core/rule.dart';
import 'package:assay/src/rule_core/rule_parameters.dart';
import 'package:assay/src/rule_core/security_class.dart';
import 'package:assay/src/rule_core/tier.dart';
import 'package:assay/src/rule_core/violation.dart';
import 'package:assay/src/rules/credential_shapes.dart';
import 'package:assay/src/rules/debug_only.dart';
import 'package:assay/src/rules/secret_bindings.dart';
import 'package:assay/src/rules/test_side.dart';
import 'package:assay/src/rules/violation_messages.dart';

/// Reports a credential written into the source as a string literal
/// without interpolation, adjacent ones joined: whoever has a copy of the
/// app can read it out of it.
///
/// It is reported where the text is of a credential shape
/// ([credentialShapeIn]: the format of a provider's tokens, a private key,
/// a URL of a webhook), wherever it is; where it is a secret-like value
/// ([looksLikeSecretValue]) bound to a credential name ([boundSecretOf]:
/// `adminPassword = '…'`, `password: '…'`, `'client_secret': '…'`) or the
/// value of an `Authorization` header, `Bearer` and a secret-like token;
/// and where it is the material of a key ([keyMaterialOf]): the text or
/// the zeros of a key of package:encrypt, or the literal key of an `Hmac`
/// of package:crypto.
///
/// Silent for a key that is public by design ([isPublicKey]: the API key
/// of a Firebase app, a publishable key, a public key of an SDK); for a
/// value that fails the test of a secret, such as a label, a route
/// (`forgotPassword = '/forgot-password'`), the name of a key of the
/// preferences (`tokenKey = 'auth_token'`), an empty text or a placeholder;
/// for a name whose last word names no credential (`passwordHint`); for a
/// value read from the environment or a `--dart-define`, which is no
/// literal; in debug-only code; and on the test side. A message names the
/// kind of the secret and the name it is bound to, never its value.
///
/// A violation covers the literal, or the creation of a key of zeros.
final class HardCodedCredential extends Rule {
  /// Creates the rule.
  const HardCodedCredential();

  @override
  String get name => 'hard_coded_credential';

  @override
  Tier get tier => Tier.blocking;

  @override
  RuleScope get scope => RuleScope.dart;

  @override
  Preset get lowestPreset => Preset.recommended;

  @override
  SecurityClass get security => _security;

  /// The security class of the rule.
  static const _security = SecurityClass([798, 321], MobileRisk.m1, 7.8);

  @override
  String get message =>
      'This is a credential written into the source: whoever has the app '
      'has it.';

  @override
  String get howToFix =>
      'Keep it out of the app: get it from your backend at run time or pass '
      'it with --dart-define-from-file from a file outside version control; '
      'a key that is public by design can stay with a justified suppression.';

  @override
  List<Violation> violationsIn(ResolvedUnit unit, RuleParameters parameters) {
    if (TestSide.holdsLibraryOf(unit)) return const [];
    final found = <(AstNode, FoundSecret)>[];
    unit.unit.accept(_Credentials(found));
    return [
      for (final (node, secret) in found)
        saying(
          violationAt(unit, node),
          message: _messageFor(secret),
          howToFix: howToFix,
        ),
    ];
  }

  static String _messageFor(FoundSecret secret) => switch (secret.boundTo) {
    final name? =>
      "This is ${secret.kind} bound to '$name', written into the source: "
          'whoever has the app has it.',
    null =>
      'This is ${secret.kind} written into the source: whoever has the app '
          'has it.',
  };
}

/// Collects each credential written into the source.
final class _Credentials extends RecursiveAstVisitor<void> {
  _Credentials(this._found);

  final List<(AstNode, FoundSecret)> _found;

  @override
  void visitSimpleStringLiteral(SimpleStringLiteral node) {
    if (node.parent is! AdjacentStrings) _judge(node, node.value);
  }

  @override
  void visitAdjacentStrings(AdjacentStrings node) {
    final value = node.stringValue;
    if (value != null) {
      _judge(node, value);
    } else {
      super.visitAdjacentStrings(node);
    }
  }

  @override
  void visitInstanceCreationExpression(InstanceCreationExpression node) {
    final material = keyMaterialOf(node);
    if (material != null && !isInDebugOnlyCode(node)) {
      _found.add((material.at, (kind: material.kind, boundTo: null)));
    }
    super.visitInstanceCreationExpression(node);
  }

  @override
  void visitImportDirective(ImportDirective node) {}

  @override
  void visitExportDirective(ExportDirective node) {}

  @override
  void visitPartDirective(PartDirective node) {}

  @override
  void visitPartOfDirective(PartOfDirective node) {}

  void _judge(StringLiteral literal, String value) {
    final kind =
        (value.isEmpty ? null : keyMaterialOf(literal)?.kind) ??
        credentialShapeIn(value)?.kind;
    final secret = kind != null
        ? (kind: kind, boundTo: null)
        : boundSecretOf(literal, value);
    if (secret != null && !isInDebugOnlyCode(literal)) {
      _found.add((literal, secret));
    }
  }
}
