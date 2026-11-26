import 'package:assay/src/rule_core/violation.dart';

/// [general], a violation that says what its rule says everywhere, with
/// [message] and [howToFix] in place of that: a violation that names what
/// it found at its place.
Violation saying(
  Violation general, {
  required String message,
  required String howToFix,
}) => Violation(
  rule: general.rule,
  file: general.file,
  range: general.range,
  message: message,
  howToFix: howToFix,
);

/// [kind], what a secret is in words with its article (`a token`), named
/// as the one at hand: `this token`, and `these credentials` for a kind of
/// no article.
String thisOne(String kind) {
  for (final article in const ['a ', 'an ']) {
    if (kind.startsWith(article)) {
      return 'this ${kind.substring(article.length)}';
    }
  }
  return 'these $kind';
}
