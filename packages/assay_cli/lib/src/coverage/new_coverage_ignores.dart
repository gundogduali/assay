import 'dart:convert';

import 'package:assay_cli/src/changes/changed_files_source.dart';
import 'package:assay_cli/src/coverage/coverage_ignores.dart';
import 'package:assay_cli/src/fingerprint/fingerprint.dart';
import 'package:assay_cli/src/result/gate_details.dart';
import 'package:crypto/crypto.dart';
import 'package:meta/meta.dart';

/// The identity of a coverage-ignore comment: what it is recognised again
/// by after the code around it has moved. It is made as the identity of a
/// suppression is.
///
/// It has four parts: the [kind] of the comment; its [file]; a digest of
/// the normalised text of the line the comment stands on, or of no line
/// for a comment for the whole file; and its ordinal among the comments of
/// the file that are alike in the parts before. Where the comment stands is
/// no part of it. Editing the line a comment stands on, the code before it
/// included, therefore makes the comment another one, but for a comment for
/// the whole file; and so do changing its kind, and moving or renaming the
/// file. Moving the end of a region does not, nor adding lines inside it:
/// the identity of a start and of an end is made of its own line, as that
/// of a suppression is made of the line it applies to.
@immutable
final class CoverageIgnoreIdentity {
  /// Creates the identity of the parts given.
  CoverageIgnoreIdentity({
    required this.kind,
    required this.file,
    required this.lineDigest,
    required this.ordinal,
  });

  /// What the comment does.
  final CoverageIgnoreKind kind;

  /// The path of the file relative to the project root, with forward
  /// slashes.
  final String file;

  /// The digest of the normalised text of the line the comment stands on:
  /// what [lineDigestOf] returns for that line. For a comment for the whole
  /// file, whose line does not matter, it is the digest of the empty text.
  final String lineDigest;

  /// The zero-based position of the comment among the comments of [file]
  /// with the same [kind] and the same [lineDigest], in the order of their
  /// lines.
  final int ordinal;

  /// The published form: one hexadecimal digest of the parts, 64 characters
  /// long. It is what a result of the gate names a new coverage-ignore
  /// comment by.
  ///
  /// It is the SHA-256 digest of the UTF-8 text of the word `coverage`, the
  /// name of the kind, the file, the line digest and the ordinal in
  /// decimal, in this order, with one NUL character between each two. The
  /// first word keeps it apart from the identity of any suppression.
  late final String published = _digestOf([
    'coverage',
    kind.name,
    file,
    lineDigest,
    '$ordinal',
  ]);

  @override
  bool operator ==(Object other) =>
      other is CoverageIgnoreIdentity && other.published == published;

  @override
  int get hashCode => published.hashCode;

  @override
  String toString() => published;
}

/// A coverage-ignore comment with its identity.
typedef IdentifiedCoverageIgnore = ({
  CoverageIgnore ignore,
  CoverageIgnoreIdentity identity,
});

/// The coverage-ignore comments of [source], the text of the file [file],
/// in the order of their lines, each with its identity: the ordinal counts
/// them in that order.
List<IdentifiedCoverageIgnore> identifiedCoverageIgnoresOf(
  String file,
  String source,
) {
  final ignores = coverageIgnoresOf(source);
  if (ignores.isEmpty) return const [];
  final lines = sourceLinesOf(source);
  final seen = <String, int>{};
  final identified = <IdentifiedCoverageIgnore>[];
  for (final ignore in ignores) {
    CoverageIgnoreIdentity at(int ordinal) => CoverageIgnoreIdentity(
      kind: ignore.kind,
      file: file,
      lineDigest: lineDigestOf(
        ignore.kind == CoverageIgnoreKind.file ? '' : lines[ignore.line - 1],
      ),
      ordinal: ordinal,
    );
    // The first of those that are alike stands for them all.
    final first = at(0);
    final ordinal = seen.update(
      first.published,
      (count) => count + 1,
      ifAbsent: () => 0,
    );
    identified.add((
      ignore: ignore,
      identity: ordinal == 0 ? first : at(ordinal),
    ));
  }
  return identified;
}

/// The new coverage-ignore comments of the changed file [file]: those of
/// [now], the text the file holds, that [before], its before-state, does
/// not hold. They are in the order of their lines.
///
/// A comment is new when the before-state holds none with its
/// [CoverageIgnoreIdentity]. One that only moved, because lines were added
/// or removed around it, is not new. Of several that are alike, as many
/// are new as the change added, and they are the last of them. A comment
/// is found in the text of each line, as the `coverage` package finds it,
/// so one that the text of a string holds is listed as well: it takes
/// lines out of the count all the same.
///
/// Every comment is new in a file that did not exist before, in one whose
/// before-state is not known and in one whose before-state could not be
/// read: that over-reports and never under-reports.
List<NewCoverageIgnore> newCoverageIgnoresOf({
  required String file,
  required String now,
  required BeforeState before,
}) {
  final found = identifiedCoverageIgnoresOf(file, now);
  if (found.isEmpty) return const [];
  final held = switch (before) {
    BeforeText(:final text) => {
      for (final (:identity, ignore: _) in identifiedCoverageIgnoresOf(
        file,
        text,
      ))
        identity,
    },
    NoBeforeState() ||
    UnknownBeforeState() ||
    UnreadableBeforeState() => const <CoverageIgnoreIdentity>{},
  };
  return [
    for (final (:ignore, :identity) in found)
      if (!held.contains(identity))
        NewCoverageIgnore(
          file: file,
          ignore: ignore,
          identity: identity.published,
        ),
  ];
}

String _digestOf(List<String> parts) =>
    '${sha256.convert(utf8.encode(parts.join('\x00')))}';
