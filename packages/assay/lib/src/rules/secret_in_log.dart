import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/token.dart';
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
import 'package:assay/src/rules/secret_reads.dart';
import 'package:assay/src/rules/test_side.dart';
import 'package:assay/src/rules/value_text.dart';
import 'package:assay/src/rules/violation_messages.dart';

/// Reports an argument of a call that writes to a log which holds a secret
/// as it is: other apps on the device, crash reports and the tools of
/// support read logs.
///
/// A call writes to a log as [isLoggingCall] tells: `print`, `debugPrint`,
/// a function or a method named `log`, any method of a logger, and the
/// functions and methods that [loggingCalls] names. An argument holds a
/// secret where it is made, by the in-function flow, from a text read by a
/// credential name ([secretTextKindIn]): the text itself, interpolated or
/// joined (`'token: $accessToken'`).
///
/// Silent for what tells nothing of the secret: its length, whether it is
/// empty, whether it is `null`, its hash code; for a value interpolated,
/// joined by `+` or among adjacent strings right after a literal text that
/// names it as no secret, though its own name is a credential name, as
/// `'FCM token: $token'` and `'FCM token: ' + token` name the token of a
/// push message (see [credentialKindOf]); for a secret handed to
/// project code first (`mask(token)`); for a value of another type, such as
/// a token of a parser or the token that cancels a request of dio; in
/// debug-only code; and on the test side. dio's `LogInterceptor` is not
/// judged: by default it prints only where assertions run, in debug
/// builds. A logger that drops its records in a release build by its
/// default filter, as package:logger's does, is judged all the same: a
/// project may give it a filter that keeps them.
///
/// A violation covers the argument.
final class SecretInLog extends Rule {
  /// Creates the rule.
  const SecretInLog();

  /// The rule parameter that names further functions and methods that
  /// write their arguments to a log.
  static const StringListRuleParameter loggingCalls = loggingCallsParameter;

  @override
  String get name => 'secret_in_log';

  @override
  Tier get tier => Tier.advisory;

  @override
  RuleScope get scope => RuleScope.dart;

  @override
  Preset get lowestPreset => Preset.recommended;

  @override
  SecurityClass get security => _security;

  /// The security class of the rule.
  static const _security = SecurityClass([532], MobileRisk.m9, 4.3);

  @override
  String get message =>
      'This writes a secret to the log, where other apps, crash reports and '
      'support tools can read it.';

  @override
  String get howToFix =>
      'Leave it out of the message, or log only that it is set.';

  @override
  RuleParameterSchema get parameterSchema =>
      const RuleParameterSchema([loggingCalls]);

  @override
  List<Violation> violationsIn(ResolvedUnit unit, RuleParameters parameters) {
    if (TestSide.holdsLibraryOf(unit)) return const [];
    final found = <(Expression, String)>[];
    unit.unit.accept(
      _LoggedSecrets(found, parameters.valueOf(loggingCalls).toSet()),
    );
    return [
      for (final (argument, kind) in found)
        saying(
          violationAt(unit, argument),
          message:
              'This writes $kind to the log, where other apps, crash '
              'reports and support tools can read it.',
          howToFix: howToFix,
        ),
    ];
  }
}

/// Collects each argument of a call that writes to a log that holds a
/// secret, with what the secret is.
final class _LoggedSecrets extends RecursiveAstVisitor<void> {
  _LoggedSecrets(this._found, this._further);

  final List<(Expression, String)> _found;
  final Set<String> _further;

  @override
  void visitArgumentList(ArgumentList node) {
    if (isLoggingCall(node.parent, _further)) {
      for (final argument in node.arguments) {
        final value = argument.argumentExpression;
        final kind = _secretKindIn(value);
        if (kind != null && !isInDebugOnlyCode(value)) {
          _found.add((value, kind));
        }
      }
    }
    super.visitArgumentList(node);
  }

  /// What the secret is that [value], an argument of a logging call,
  /// writes, in words for a message, or `null` where it writes none. Of a
  /// text made of parts ([_partsOf]), each part that is no literal text
  /// counts but one that the literal text right before it names as no
  /// secret.
  static String? _secretKindIn(Expression value) {
    var label = StringBuffer();
    for (final part in _partsOf(value)) {
      if (part is String) {
        label.write(part);
        continue;
      }
      if (part is! Expression) continue;
      final kind = secretTextKindIn(part);
      if (kind != null && !_namesNoSecret('$label', part)) return kind;
      label = StringBuffer();
    }
    return null;
  }

  /// The parts of [text] one after the other, each the text of a literal
  /// or an expression it is made of: the texts and the values of an
  /// interpolation, the strings of adjacent ones and the operands of a
  /// `+`, in parentheses or not; [text] itself where it is none of those.
  static List<Object> _partsOf(Expression text) => switch (text) {
    ParenthesizedExpression(:final expression) => _partsOf(expression),
    SimpleStringLiteral(:final value) => [value],
    StringInterpolation(:final elements) => [
      for (final element in elements)
        switch (element) {
          InterpolationString(:final value) => value,
          InterpolationExpression(:final expression) => expression,
        },
    ],
    AdjacentStrings(:final strings) => [
      for (final string in strings) ..._partsOf(string),
    ],
    BinaryExpression(:final operator, :final leftOperand, :final rightOperand)
        when operator.type == TokenType.PLUS =>
      [..._partsOf(leftOperand), ..._partsOf(rightOperand)],
    _ => [text],
  };

  /// Whether [label], the text of a message right before [value], names
  /// it as a value that is no secret: read as a name, its last word is the
  /// last word of the name of the secret that [value] is made from, a
  /// credential name by itself, and the label is none, as `FCM token`
  /// names the token of a push message.
  static bool _namesNoSecret(String label, Expression value) {
    final secret = switch (fromSecretText.sourceOf(value)) {
      SimpleIdentifier(:final name) => name,
      PrefixedIdentifier(:final identifier) => identifier.name,
      PropertyAccess(:final propertyName) => propertyName.name,
      _ => null,
    };
    if (secret == null) return false;
    final named = [
      for (final word in _labelWord.allMatches(label)) word[0]?.toLowerCase(),
    ].join('_');
    final last = NameWords.of(secret).last;
    return NameWords.of(named).last == last &&
        credentialKindOf(last) != null &&
        credentialKindOf(named) == null;
  }

  /// A word of the text of a message.
  static final _labelWord = RegExp('[A-Za-z0-9]+');
}
