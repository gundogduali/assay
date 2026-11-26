import 'package:assay/assay.dart';
import 'package:assay_cli/src/fingerprint/fingerprint.dart';
import 'package:meta/meta.dart';

/// What a violation in a result comes from.
enum ViolationSource {
  /// A rule of assay, judged by assay's engine.
  assay('assay'),

  /// The standard analysis command: an SDK lint, or a warning of the
  /// analyzer's own.
  sdk('sdk'),

  /// A cross-file check.
  crossFile('cross_file'),

  /// An asset check, which reports and never judges: its results enter
  /// neither the gate nor the baseline.
  assets('assets'),

  /// A project-file check: a check of a file that is no Dart source and
  /// that the app ships or is built with.
  projectFile('project_file');

  const ViolationSource(this.key);

  /// The name of the source in the result schema.
  final String key;

  /// Whether a result of this source is of the whole project rather than
  /// of a file that a change holds: a result of a cross-file check or of a
  /// project-file check, which the baseline applies to on a change as
  /// well.
  bool get isWholeProject => this == crossFile || this == projectFile;
}

/// What the baseline says of a violation it applies to.
enum BaselineState {
  /// The baseline holds the violation.
  known('known'),

  /// A baseline was consulted, and it does not hold the violation.
  notKnown('new');

  const BaselineState(this.key);

  /// The name of the state in the result schema.
  final String key;
}

/// One violation in a result: what the rule returned, with the rule's tier,
/// the file as the result names it and the fingerprint of the violation.
@immutable
final class ResultViolation {
  /// Creates a violation of the rule named [rule].
  const ResultViolation({
    required this.rule,
    required this.source,
    required this.tier,
    required this.file,
    required this.range,
    required this.message,
    required this.howToFix,
    required this.fingerprint,
    this.fixAvailable = false,
    this.relatedPlaces = const [],
    this.security,
    bool ofTheWholeFile = false,
  }) : isOfWholeFile = ofTheWholeFile || source == ViolationSource.assets;

  /// The most related places a violation holds, which the result schema
  /// allows: a check that finds more names the first of them.
  static const mostRelatedPlaces = 10;

  /// The name of the rule that is violated.
  final String rule;

  /// What the violation comes from.
  final ViolationSource source;

  /// The tier of that rule.
  final Tier tier;

  /// The path of the file relative to the project root, with forward slashes.
  final String file;

  /// Where in [file] the violation is.
  final ViolationRange range;

  /// What is wrong at this place.
  final String message;

  /// One line that says how to fix the violation. It is empty for a
  /// violation from the standard analysis command for which the command
  /// gave no correction text.
  final String howToFix;

  /// The identity by which the violation is recognised again after the code
  /// around it has moved.
  final Fingerprint fingerprint;

  /// Whether a fix removes the violation.
  final bool fixAvailable;

  /// The other places of the code the violation is about, beside its own,
  /// in the order of their paths and lines: for a result of the cross-file
  /// check `duplicated_code`, a duplicated region, the other copies of its
  /// code, at most [mostRelatedPlaces] of them. Empty for every other
  /// violation.
  ///
  /// Its [message] names the places as well, so that a reporter whose
  /// format has no place for them writes the message and loses nothing.
  final List<RelatedPlace> relatedPlaces;

  /// The security class of the rule, for a violation of a rule of security:
  /// the weaknesses, the mobile risk and the severity it reports, which the
  /// SARIF reporter writes into the descriptor of the rule; for a result
  /// of a project-file check, each of which has one, the class of the
  /// check. `null` for a violation of every other rule, of an SDK lint, of
  /// a cross-file check and of an asset check.
  final SecurityClass? security;

  /// Whether the violation is of its file as a whole, a file that is not
  /// Dart source and has no meaningful line: a result of an asset check,
  /// at an image or another declared asset, and a result of a project-file
  /// check that is made so, such as one of a key store. Its [range] is then
  /// the empty one at the start of the file, which stands for the file as a
  /// whole, and a reporter shows no line of it where its format has a
  /// place without one.
  final bool isOfWholeFile;

  /// The [message] and, on a line below it, the [howToFix] text, where the
  /// violation has one: what a reporter writes of the violation where its
  /// format has one text for both.
  String get messageWithHowToFix =>
      [message, if (howToFix.isNotEmpty) howToFix].join('\n');

  @override
  String toString() => '$rule at $file:$range: $message';
}

/// Another place of the code a violation is about, which a result names
/// beside the place of the violation: another copy of the code of a
/// duplicated region.
@immutable
final class RelatedPlace {
  /// Creates the place of [range] in [file].
  const RelatedPlace({required this.file, required this.range});

  /// The path of the file relative to the project root, with forward slashes.
  final String file;

  /// Where in [file] the place is.
  final ViolationRange range;

  @override
  bool operator ==(Object other) =>
      other is RelatedPlace && other.file == file && other.range == range;

  @override
  int get hashCode => Object.hash(file, range);

  @override
  String toString() => '$file:$range';
}

/// One suppression of a judged file.
@immutable
final class ResultSuppression {
  /// Creates the record of [suppression] in [file].
  const ResultSuppression({required this.file, required this.suppression});

  /// The path of the file relative to the project root, with forward slashes.
  final String file;

  /// The suppression as the suppression scanner read it.
  final Suppression suppression;
}
