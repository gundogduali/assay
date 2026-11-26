/// Violations and compile errors built by hand, for the tests of the
/// reporters and of the gate.
library;

import 'package:assay/assay.dart';
import 'package:assay_cli/assay_cli.dart';

/// A range on one line.
ViolationRange rangeAt(int line, int startColumn, int endColumn) =>
    ViolationRange(
      startLine: line,
      startColumn: startColumn,
      endLine: line,
      endColumn: endColumn,
    );

/// A compile error on [line] of [file].
CompileError compileErrorIn(
  String file, {
  int line = 3,
  String code = 'invalid_assignment',
  String message = "A value of type 'String' can't be assigned to 'int'.",
}) => CompileError(
  file: file,
  range: rangeAt(line, 15, 19),
  code: code,
  message: message,
);

/// What a violation built by hand reports: the rule it is of, with the
/// tier and the security class of the rule and where the violation comes
/// from, what it says and how to fix it.
final class Reported {
  /// What a blocking violation of `avoid_dynamic` reports, with the parts
  /// given in place of its own: a violation of a rule of security where
  /// [security] is given.
  const Reported({
    this.rule = 'avoid_dynamic',
    this.tier = Tier.blocking,
    this.source = ViolationSource.assay,
    this.message = 'The type is dynamic.',
    this.howToFix = 'Name the type.',
    this.fixAvailable = false,
    this.security,
  });

  /// What an advisory violation of `max_function_length` reports, with the
  /// parts given in place of its own.
  const Reported.advisory({
    this.rule = 'max_function_length',
    this.message = 'The function is 72 lines long; the limit is 60.',
    this.howToFix = 'Split the function.',
  }) : tier = Tier.advisory,
       source = ViolationSource.assay,
       fixAvailable = false,
       security = null;

  /// What a result of the cross-file check `unused_code` reports, with the
  /// parts given in place of its own.
  const Reported.crossFile({
    this.rule = 'unused_code',
    this.message = 'Nothing uses this function.',
    this.howToFix = 'Remove it, or use it.',
  }) : tier = Tier.advisory,
       source = ViolationSource.crossFile,
       fixAvailable = false,
       security = null;

  /// What a result of the cross-file check `duplicated_code` reports, with
  /// the parts given in place of its own.
  const Reported.duplicatedCode({
    this.rule = 'duplicated_code',
    this.message = 'This block of 12 lines is duplicated at lib/b.dart:20-31.',
    this.howToFix =
        'Move the shared code into one function, widget or class, and use '
        'it from each place.',
  }) : tier = Tier.advisory,
       source = ViolationSource.crossFile,
       fixAvailable = false,
       security = null;

  /// What a result of the asset check `unused_assets` reports, with the
  /// parts given in place of its own.
  const Reported.asset({
    this.rule = 'unused_assets',
    this.message = 'No Dart source of the project names the asset.',
    this.howToFix = 'Delete the file.',
  }) : tier = Tier.advisory,
       source = ViolationSource.assets,
       fixAvailable = false,
       security = null;

  /// What a result of the project-file check `debuggable_app` reports,
  /// with the parts given in place of its own.
  const Reported.projectFile({
    this.rule = 'debuggable_app',
    this.message = 'The release build of the app can be debugged.',
    this.howToFix = 'Take android:debuggable out of the manifest.',
    this.security = const SecurityClass([489], MobileRisk.m8, 6.5),
  }) : tier = Tier.advisory,
       source = ViolationSource.projectFile,
       fixAvailable = false;

  /// The name of the rule.
  final String rule;

  /// The tier of the rule.
  final Tier tier;

  /// Where the violation comes from.
  final ViolationSource source;

  /// What the violation says.
  final String message;

  /// How to fix it.
  final String howToFix;

  /// Whether a fix can be applied by a tool.
  final bool fixAvailable;

  /// The security class of the rule, or `null` for a rule that has none.
  final SecurityClass? security;
}

/// A violation in [file] that reports [of]: a blocking one of
/// `avoid_dynamic` unless given. Its fingerprint is its own as long as no
/// other violation of the same rule in [file] starts on [line].
ResultViolation violationIn(
  String file, {
  int line = 12,
  int column = 9,
  Reported of = const Reported(),
}) => ResultViolation(
  rule: of.rule,
  source: of.source,
  tier: of.tier,
  file: file,
  range: rangeAt(line, column, column + 7),
  message: of.message,
  howToFix: of.howToFix,
  fingerprint: Fingerprint(
    rule: of.rule,
    file: file,
    lineDigest: 'the line $line',
    ordinal: 0,
  ),
  fixAvailable: of.fixAvailable,
  security: of.security,
);

/// An advisory violation in [file].
ResultViolation advisoryIn(
  String file, {
  Reported of = const Reported.advisory(),
}) => violationIn(file, line: 40, column: 1, of: of);

/// A result of a cross-file check in [file].
ResultViolation crossFileIn(
  String file, {
  int line = 5,
  Reported of = const Reported.crossFile(),
}) => violationIn(file, line: line, column: 1, of: of);

/// A place of 12 lines in [file] from [line] on, from the first column of
/// its first line to the end of the code on its last, as a related place
/// of a violation names one.
RelatedPlace placeIn(String file, {int line = 3}) => RelatedPlace(
  file: file,
  range: ViolationRange(
    startLine: line,
    startColumn: 1,
    endLine: line + 11,
    endColumn: 4,
  ),
);

/// A result of the cross-file check `duplicated_code` in [file]: a region
/// of 12 lines from [line] on, whose code is copied at the places [copies],
/// its related places. Its fingerprint is its own as long as no other
/// region in [file] starts on [line].
ResultViolation duplicatedIn(
  String file, {
  required List<RelatedPlace> copies,
  int line = 5,
}) {
  const of = Reported.duplicatedCode();
  return ResultViolation(
    rule: of.rule,
    source: of.source,
    tier: of.tier,
    file: file,
    range: placeIn(file, line: line).range,
    message: of.message,
    howToFix: of.howToFix,
    fingerprint: Fingerprint(
      rule: of.rule,
      file: file,
      lineDigest: 'the line $line',
      ordinal: 0,
    ),
    relatedPlaces: copies,
  );
}

/// A result of an asset check at [file], a file that is not Dart source,
/// placed as the asset checks place one: at the empty range at the start
/// of the file, which stands for the file as a whole.
ResultViolation assetResultAt(
  String file, {
  Reported of = const Reported.asset(),
}) => ResultViolation(
  rule: of.rule,
  source: of.source,
  tier: of.tier,
  file: file,
  range: rangeAt(1, 1, 1),
  message: of.message,
  howToFix: of.howToFix,
  fingerprint: Fingerprint(
    rule: of.rule,
    file: file,
    lineDigest: 'no line',
    ordinal: 0,
  ),
);
