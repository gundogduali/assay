import 'package:meta/meta.dart';

/// One place in the source where a rule's constraint is broken.
@immutable
final class Violation {
  /// Creates a violation of the rule named [rule] at [range] in [file].
  ///
  /// [takesOverAt] is the range of the violation of another rule that this
  /// one takes over, where that is not [range].
  const Violation({
    required this.rule,
    required this.file,
    required this.range,
    required this.message,
    required this.howToFix,
    this.isOfWholeFile = false,
    ViolationRange? takesOverAt,
    this.isOutsideSdkDiagnostic = false,
  }) : _takesOverAt = takesOverAt;

  /// The name of the rule that is violated.
  final String rule;

  /// The path of the file the violation is in, as the analyzer gives it for
  /// the compilation unit.
  final String file;

  /// Where in [file] the violation is.
  final ViolationRange range;

  /// What is wrong at this place.
  final String message;

  /// One line that says how to fix the violation.
  final String howToFix;

  /// Whether the violation is of the file as a whole, such as a file over
  /// its length limit. No line of the file is then what is wrong: [range]
  /// only says where the violation is shown, and the fingerprint of the
  /// violation uses the empty text in place of a line.
  final bool isOfWholeFile;

  /// Where in [file] this violation takes over a violation of a rule that
  /// its rule takes over, by the `takesOver` of its rule: a violation of
  /// such a rule whose range is this one is not reported where [rule]
  /// judges the file. It is [range] unless the violation says otherwise, as
  /// one that covers a lookup takes over the violation of the `!` after it.
  ViolationRange get takesOverAt => _takesOverAt ?? range;

  final ViolationRange? _takesOverAt;

  /// Whether this violation is of a form that the diagnostic of the Dart SDK
  /// its rule names, by its `reportedBySdk`, leaves out, so that it is
  /// reported where that diagnostic is in effect as well. It is `false`
  /// unless the violation says otherwise: a rule names that diagnostic
  /// because it reports the rule's defect, and a violation that it does not
  /// report says so.
  final bool isOutsideSdkDiagnostic;

  @override
  bool operator ==(Object other) =>
      other is Violation &&
      other.rule == rule &&
      other.file == file &&
      other.range == range &&
      other.message == message &&
      other.howToFix == howToFix &&
      other.isOfWholeFile == isOfWholeFile &&
      other.takesOverAt == takesOverAt &&
      other.isOutsideSdkDiagnostic == isOutsideSdkDiagnostic;

  @override
  int get hashCode => Object.hash(
    rule,
    file,
    range,
    message,
    howToFix,
    isOfWholeFile,
    takesOverAt,
    isOutsideSdkDiagnostic,
  );

  @override
  String toString() => '$rule at $file:$range: $message';
}

/// The stretch of source a violation covers.
///
/// Lines and columns are one-based. The start is the first character of the
/// range; the end is the position directly after its last character.
@immutable
final class ViolationRange {
  /// Creates a range from [startLine]:[startColumn] up to, and not including,
  /// [endLine]:[endColumn].
  const ViolationRange({
    required this.startLine,
    required this.startColumn,
    required this.endLine,
    required this.endColumn,
  });

  /// The one-based line of the first character.
  final int startLine;

  /// The one-based column of the first character.
  final int startColumn;

  /// The one-based line of the position directly after the last character.
  final int endLine;

  /// The one-based column of the position directly after the last character.
  final int endColumn;

  @override
  bool operator ==(Object other) =>
      other is ViolationRange &&
      other.startLine == startLine &&
      other.startColumn == startColumn &&
      other.endLine == endLine &&
      other.endColumn == endColumn;

  @override
  int get hashCode => Object.hash(startLine, startColumn, endLine, endColumn);

  @override
  String toString() => '$startLine:$startColumn-$endLine:$endColumn';
}
