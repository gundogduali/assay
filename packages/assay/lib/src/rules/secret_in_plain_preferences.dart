import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/visitor.dart';
import 'package:assay/src/configuration/configuration.dart' show Preset;
import 'package:assay/src/rule_core/resolved_unit.dart';
import 'package:assay/src/rule_core/rule.dart';
import 'package:assay/src/rule_core/rule_parameters.dart';
import 'package:assay/src/rule_core/security_class.dart';
import 'package:assay/src/rule_core/tier.dart';
import 'package:assay/src/rule_core/violation.dart';
import 'package:assay/src/rules/credential_names.dart';
import 'package:assay/src/rules/debug_only.dart';
import 'package:assay/src/rules/package_members.dart';
import 'package:assay/src/rules/secret_reads.dart';
import 'package:assay/src/rules/test_side.dart';
import 'package:assay/src/rules/url_values.dart';
import 'package:assay/src/rules/violation_messages.dart';

/// Reports a credential that shared_preferences keeps: it writes its values
/// into a file of the app as plain text, which a backup, a rooted device
/// or a jailbroken one gives away.
///
/// It is a `setString` or a `setStringList` of `SharedPreferences`,
/// `SharedPreferencesAsync` or `SharedPreferencesWithCache` whose key is a
/// credential name ([credentialKindOf]), split into words as a name is
/// (`'refresh_token'`), written as a literal or held by a constant
/// (`kRefreshTokenKey`); or whose value is made, by the in-function flow,
/// from a text read by a credential name ([secretTextKindIn]: `token`,
/// `session.accessToken`), for a list of texts an element of the list
/// literal it is given.
///
/// Silent for the token of push messages and the token of a page of
/// results (`fcm_token`, `deviceToken`, `nextPageToken`), which are no
/// credentials, and for a value kept under a key that names one
/// ([namesTokenOfNoSecret]), whatever the name of the value: the key tells
/// what is kept; for `setBool`, `setInt` and `setDouble`
/// (`rememberPassword: true` keeps no secret); in debug-only code; and on
/// the test side.
///
/// A violation covers the call, from the name of its method on.
final class SecretInPlainPreferences extends Rule {
  /// Creates the rule.
  const SecretInPlainPreferences();

  @override
  String get name => 'secret_in_plain_preferences';

  @override
  Tier get tier => Tier.advisory;

  @override
  RuleScope get scope => RuleScope.flutter;

  @override
  Preset get lowestPreset => Preset.recommended;

  @override
  SecurityClass get security => _security;

  /// The security class of the rule.
  static const _security = SecurityClass([312, 922], MobileRisk.m9, 5.5);

  @override
  String get message =>
      "SharedPreferences keeps this secret in plain text in the app's "
      'files.';

  @override
  String get howToFix =>
      "Keep it in the platform's secure store (Keychain, Keystore), for "
      'example through flutter_secure_storage.';

  @override
  List<Violation> violationsIn(ResolvedUnit unit, RuleParameters parameters) {
    if (TestSide.holdsLibraryOf(unit)) return const [];
    final found = <(MethodInvocation, String)>[];
    unit.unit.accept(_KeptSecrets(unit.unit, found));
    return [
      for (final (call, kind) in found)
        saying(
          violationBetween(unit, call.methodName, call.argumentList),
          message:
              'SharedPreferences keeps ${thisOne(kind)} in plain text in '
              "the app's files.",
          howToFix: howToFix,
        ),
    ];
  }
}

/// The classes of shared_preferences that keep values.
const _preferences = [
  KnownClass('shared_preferences', 'SharedPreferences'),
  KnownClass('shared_preferences', 'SharedPreferencesAsync'),
  KnownClass('shared_preferences', 'SharedPreferencesWithCache'),
];

/// The methods of [_preferences] that keep a text or a list of texts.
const _keepingTexts = {'setString', 'setStringList'};

/// What secret [call], a call that keeps a text, keeps, in words for a
/// message: what its key names, or what its value is made from where its
/// key names no token that is no secret; `null` where it keeps none.
String? _keptSecretOf(MethodInvocation call, CompilationUnit unit) {
  final arguments = call.argumentList;
  final key = positionalArgument(arguments, 0);
  final keyText = key == null ? null : UrlValue.wholeTextOf(key, unit);
  if (keyText != null) {
    final named = credentialKindOf(keyText);
    if (named != null) return named;
    if (namesTokenOfNoSecret(keyText)) return null;
  }
  final value = positionalArgument(arguments, 1);
  final values = switch (value) {
    ListLiteral(:final elements) => elements.whereType<Expression>(),
    null => const <Expression>[],
    _ => [value],
  };
  return values.map(secretTextKindIn).nonNulls.firstOrNull;
}

/// Collects each call of shared_preferences that keeps a secret, with
/// what the secret is.
final class _KeptSecrets extends RecursiveAstVisitor<void> {
  _KeptSecrets(this._unit, this._found);

  final CompilationUnit _unit;
  final List<(MethodInvocation, String)> _found;

  @override
  void visitMethodInvocation(MethodInvocation node) {
    final element = node.methodName.element;
    if (_preferences.any((known) => known.hasMember(element, _keepingTexts)) &&
        !isInDebugOnlyCode(node)) {
      final kind = _keptSecretOf(node, _unit);
      if (kind != null) _found.add((node, kind));
    }
    super.visitMethodInvocation(node);
  }
}
