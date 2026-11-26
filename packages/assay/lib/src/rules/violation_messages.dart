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
