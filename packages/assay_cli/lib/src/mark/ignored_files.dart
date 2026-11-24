import 'package:assay_cli/src/mark/mark_entries.dart';
import 'package:meta/meta.dart';

/// The ignored files of a session: the Dart files of the project that git
/// ignored when the session was first observed, as far as assay's engine
/// would judge them at all.
///
/// Git does not name a file that an ignore file hides, so a file that is
/// ignored only since the session was first observed would be no changed
/// file. The gate compares the files git ignores now with these: one that
/// is ignored now and was not then is a changed file, and one that was
/// ignored then stays out, as the build output and the generated files of
/// a project do.
///
/// It is one part of a mark of the project, kept as one entry of the
/// per-session store or of a mark file, taken once with the session
/// base and never updated. A session has none when it was first observed
/// outside a repository, or by a version of assay that took none.
@immutable
final class IgnoredFiles {
  /// Creates the ignored files [files], each by its path relative to the
  /// project root, with forward slashes, as git names it.
  IgnoredFiles(Iterable<String> files) : files = Set.unmodifiable(files);

  /// The name of the entry of a mark that holds the
  /// ignored files.
  static const entry = 'ignoredFiles';

  /// The ignored files that [state], the entries of a mark, keep, or
  /// `null` when they keep none.
  ///
  /// Throws what [MarkEntries.notA] gives when the entry is no list of paths.
  static IgnoredFiles? of(MarkEntries<Object?> state) => switch (state[entry]) {
    null => null,
    final List<Object?> files when files.every((file) => file is String) =>
      IgnoredFiles(files.cast<String>()),
    _ => throw state.notA(entry, 'a list of ignored files'),
  };

  /// The paths of the files.
  final Set<String> files;

  /// [state], the entries of a mark, with these
  /// files as the ignored files of the session, in the order of their
  /// paths.
  Holder storedIn<Holder>(MarkEntries<Holder> state) =>
      state.withEntry(entry, files.toList()..sort());

  @override
  bool operator ==(Object other) =>
      other is IgnoredFiles &&
      other.files.length == files.length &&
      other.files.containsAll(files);

  @override
  int get hashCode => Object.hashAllUnordered(files);

  @override
  String toString() => 'IgnoredFiles(${files.length})';
}
