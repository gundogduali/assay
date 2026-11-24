import 'package:assay_cli/src/fingerprint/fingerprint.dart';
import 'package:assay_cli/src/mark/mark_entries.dart';
import 'package:meta/meta.dart';

/// The cross-file mark of a session: the fingerprints of the results of
/// the cross-file checks that stood in the project when the session was
/// first observed.
///
/// The gate at turn end hands over only the results of the cross-file
/// checks that are not in the mark: the dead code that the session's
/// change left behind, and none that stood before it. A result in the mark
/// is told apart by its fingerprint, so one that the change keeps, or
/// that it removes and brings back as it was, is not handed over; and the
/// full report lists it all the same.
///
/// It is one part of a mark of the project, kept as one entry of the
/// per-session store or of a mark file, taken once with the other
/// marks and never updated. A session has none where no check ran when it
/// was first observed, or where it was first observed by a version of
/// assay that took none: nothing then stood, as far as the gate knows.
@immutable
final class CrossFileMark {
  /// Creates the mark of the results whose fingerprints, in the published
  /// form, are [fingerprints].
  CrossFileMark(Iterable<String> fingerprints)
    : fingerprints = Set.unmodifiable(fingerprints);

  /// The mark of the results with [fingerprints].
  CrossFileMark.ofResults(Iterable<Fingerprint> fingerprints)
    : this([for (final fingerprint in fingerprints) fingerprint.published]);

  /// The mark that [state], the entries of a mark, keep; [empty] when they
  /// keep none.
  ///
  /// Throws what [MarkEntries.notA] gives when the entry is no list of
  /// fingerprints.
  factory CrossFileMark.of(MarkEntries<Object?> state) =>
      switch (state[entry]) {
        null => empty,
        final List<Object?> keys when keys.every((key) => key is String) =>
          CrossFileMark(keys.cast<String>()),
        _ => throw state.notA(entry, 'a cross-file mark'),
      };

  /// The mark under which no result stood.
  static final CrossFileMark empty = CrossFileMark(const []);

  /// The name of the entry of a mark that holds the mark.
  static const entry = 'crossFileMark';

  /// The published forms of the fingerprints of the results that stood.
  final Set<String> fingerprints;

  /// Whether the result with [fingerprint] stood when the session was first
  /// observed.
  bool contains(Fingerprint fingerprint) =>
      fingerprints.contains(fingerprint.published);

  /// [state], the entries of a mark, with this
  /// mark as the cross-file mark of the session, in the order of the
  /// fingerprints.
  Holder storedIn<Holder>(MarkEntries<Holder> state) =>
      state.withEntry(entry, fingerprints.toList()..sort());

  @override
  bool operator ==(Object other) =>
      other is CrossFileMark &&
      other.fingerprints.length == fingerprints.length &&
      other.fingerprints.containsAll(fingerprints);

  @override
  int get hashCode => Object.hashAllUnordered(fingerprints);

  @override
  String toString() => 'CrossFileMark(${fingerprints.length})';
}
