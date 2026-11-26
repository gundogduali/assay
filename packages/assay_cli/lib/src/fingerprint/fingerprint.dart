import 'dart:convert';

import 'package:analyzer/source/line_info.dart';
import 'package:crypto/crypto.dart';
import 'package:meta/meta.dart';

/// The fingerprint of a violation: the identity by which it is recognised
/// again after the code around it has moved.
///
/// It has four parts: the [rule], the [file], a digest of the normalised text
/// of the line the violation starts on, and the ordinal of the violation
/// among the violations of the same rule in the same file with the same
/// digest. Editing the line therefore makes the violation another one, and
/// so does moving or renaming the file. A result of a project-file check
/// gives, in place of its line, its place and the text of its range, so
/// that an edit of other text on its line keeps it the result it was.
@immutable
final class Fingerprint {
  /// Creates the fingerprint of the four parts given.
  Fingerprint({
    required this.rule,
    required this.file,
    required this.lineDigest,
    required this.ordinal,
  }) : published = _digestOf([rule, file, lineDigest, '$ordinal'].join('\x00'));

  /// The name of the rule that is violated: a rule of assay, an SDK lint or
  /// a cross-file check.
  final String rule;

  /// The path of the file relative to the project root, with forward slashes
  /// on every platform.
  final String file;

  /// The digest of the normalised text of the line the violation starts on:
  /// what [lineDigestOf] returns for that line. For a violation with no
  /// meaningful line it is the digest of the empty text.
  final String lineDigest;

  /// The zero-based position of the violation among the violations of
  /// [rule] in [file] whose line has the same [lineDigest], in source order.
  final int ordinal;

  /// The published form: one hexadecimal digest of the four parts, 64
  /// characters long.
  ///
  /// It is the SHA-256 digest of the UTF-8 text of the rule, the file, the
  /// line digest and the ordinal in decimal, in this order, with one NUL
  /// character between each two.
  final String published;

  @override
  bool operator ==(Object other) =>
      other is Fingerprint &&
      other.rule == rule &&
      other.file == file &&
      other.lineDigest == lineDigest &&
      other.ordinal == ordinal;

  @override
  int get hashCode => Object.hash(rule, file, lineDigest, ordinal);

  @override
  String toString() => published;
}

/// The fingerprints of [violations], in the order given.
///
/// A violation is given as the name of its rule, its file as a result names
/// it, and the text of the line it starts on, as it stands in the file; the
/// empty text for a violation with no meaningful line, such as a file over
/// its length limit. The violations of one file are to be given in source
/// order, because the ordinal counts them in the order given.
List<Fingerprint> fingerprintsOf(
  Iterable<({String rule, String file, String line})> violations,
) {
  final seen = <(String, String, String), int>{};
  final fingerprints = <Fingerprint>[];
  for (final (:rule, :file, :line) in violations) {
    final lineDigest = lineDigestOf(line);
    final ordinal = seen.update(
      (rule, file, lineDigest),
      (count) => count + 1,
      ifAbsent: () => 0,
    );
    fingerprints.add(
      Fingerprint(
        rule: rule,
        file: file,
        lineDigest: lineDigest,
        ordinal: ordinal,
      ),
    );
  }
  return fingerprints;
}

/// The digest of the normalised text of [line]: the SHA-256 digest of its
/// UTF-8 text, in hexadecimal, 64 characters long.
String lineDigestOf(String line) => _digestOf(normalisedLine(line));

/// The normalised text of [line]: trimmed, with each run of whitespace
/// collapsed to one space.
///
/// A line terminator is whitespace, so a line reads the same whichever way
/// the file ends its lines.
String normalisedLine(String line) =>
    line.split(_whitespace).where((word) => word.isNotEmpty).join(' ');

/// The text of the one-based [line] of [content], the text of a file whose
/// lines start where [lineInfo] says. It is empty for a line the file does
/// not have.
String lineAt(String content, LineInfo lineInfo, int line) {
  if (line < 1 || line > lineInfo.lineCount) return '';
  final start = lineInfo.getOffsetOfLine(line - 1);
  final end = line < lineInfo.lineCount
      ? lineInfo.getOffsetOfLine(line)
      : content.length;
  return content.substring(start, end);
}

final _whitespace = RegExp(r'\s+');

String _digestOf(String text) => '${sha256.convert(utf8.encode(text))}';
