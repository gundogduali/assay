import 'dart:convert';

import 'package:assay/assay.dart';
import 'package:assay_cli/src/changes/changed_files_source.dart';
import 'package:assay_cli/src/changes/placed_suppression.dart';
import 'package:assay_cli/src/fingerprint/fingerprint.dart';
import 'package:assay_cli/src/result/result.dart';
import 'package:crypto/crypto.dart';
import 'package:meta/meta.dart';

/// The identity of a suppression: what it is recognised again by after the
/// code around it has moved. It is of the same kind as the fingerprint of a
/// violation.
///
/// It has four parts: the [codes] the suppression names, with whether it is
/// for one location or for the whole file; its [file]; a digest of the
/// normalised text of the line it applies to; and its ordinal among the
/// suppressions of the file that are alike in the parts before. Where the
/// suppression stands is no part of it, and neither is whether it has a
/// justification. Editing the line it applies to therefore makes the
/// suppression another one, and so does naming another code, widening it
/// to the whole file, and moving or renaming the file.
@immutable
final class SuppressionIdentity {
  /// Creates the identity of the parts given. The order the [codes] are
  /// written in does not matter, and neither does a code written twice.
  SuppressionIdentity({
    required Iterable<String> codes,
    required this.scope,
    required this.file,
    required this.lineDigest,
    required this.ordinal,
  }) : codes = List.unmodifiable({...codes}.toList()..sort());

  /// The codes the suppression names, each once, in the order of their
  /// names.
  final List<String> codes;

  /// Whether the suppression is for one location or for the whole file.
  final SuppressionScope scope;

  /// The path of the file relative to the project root, with forward
  /// slashes.
  final String file;

  /// The digest of the normalised text of the line the suppression applies
  /// to: what [lineDigestOf] returns for that line. For a suppression for
  /// the whole file, which applies to no line, it is the digest of the
  /// empty text.
  final String lineDigest;

  /// The zero-based position of the suppression among the suppressions of
  /// [file] with the same [codes], the same [scope] and the same
  /// [lineDigest], in source order.
  final int ordinal;

  /// The published form: one hexadecimal digest of the parts, 64 characters
  /// long. It is what the session's record of what was delivered holds a
  /// new suppression by.
  ///
  /// It is the SHA-256 digest of the UTF-8 text of the scope, the codes
  /// with a comma between each two, the file, the line digest and the
  /// ordinal in decimal, in this order, with one NUL character between
  /// each two.
  late final String published = _digestOf([
    scope.name,
    codes.join(','),
    file,
    lineDigest,
    '$ordinal',
  ]);

  @override
  bool operator ==(Object other) =>
      other is SuppressionIdentity && other.published == published;

  @override
  int get hashCode => published.hashCode;

  @override
  String toString() => published;
}

/// The identities of [suppressions], the suppressions of the file [file]
/// in source order, in the order given: the ordinal counts them in it.
List<SuppressionIdentity> suppressionIdentitiesOf(
  String file,
  Iterable<PlacedSuppression> suppressions,
) {
  final seen = <String, int>{};
  final identities = <SuppressionIdentity>[];
  for (final PlacedSuppression(:suppression, :appliesToText) in suppressions) {
    SuppressionIdentity at(int ordinal) => SuppressionIdentity(
      codes: suppression.codes,
      scope: suppression.scope,
      file: file,
      lineDigest: lineDigestOf(appliesToText ?? ''),
      ordinal: ordinal,
    );
    // The first of those that are alike stands for them all.
    final first = at(0);
    final ordinal = seen.update(
      first.published,
      (count) => count + 1,
      ifAbsent: () => 0,
    );
    identities.add(ordinal == 0 ? first : at(ordinal));
  }
  return identities;
}

/// The new suppressions of the changed file [file]: the suppressions in
/// [now], the text the file holds, that [before], its before-state, does
/// not hold. They are in source order.
///
/// A suppression is new when the before-state holds none with its
/// [SuppressionIdentity]. One that only moved, because lines were added or
/// removed around it, is not new, and neither is one that gained or lost
/// its justification. Of several that are alike, as many are new as the
/// change added, and they are the last of them.
///
/// Every suppression is new in a file that did not exist before, and in
/// one whose before-state is not known: that over-reports and never
/// under-reports.
List<NewSuppression> newSuppressionsOf({
  required String file,
  required String now,
  required BeforeState before,
}) {
  final suppressions = placedSuppressionsOf(now);
  if (suppressions.isEmpty) return const [];
  final held = suppressionIdentitiesOf(file, switch (before) {
    BeforeText(:final text) => placedSuppressionsOf(text),
    BeforeSuppressions(:final suppressions) => suppressions,
    NoBeforeState() || UnknownBeforeState() => const [],
  }).toSet();
  final identities = suppressionIdentitiesOf(file, suppressions);
  return [
    for (final (index, placed) in suppressions.indexed)
      if (!held.contains(identities[index]))
        NewSuppression(
          file: file,
          suppression: placed.suppression,
          identity: identities[index].published,
        ),
  ];
}

String _digestOf(List<String> parts) =>
    '${sha256.convert(utf8.encode(parts.join('\x00')))}';
