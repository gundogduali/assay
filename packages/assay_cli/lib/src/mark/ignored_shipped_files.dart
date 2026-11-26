import 'dart:io';

import 'package:assay_cli/src/changes/git.dart';
import 'package:assay_cli/src/mark/mark_entries.dart';
import 'package:assay_cli/src/project_files/project_file_facts.dart';
import 'package:crypto/crypto.dart';
import 'package:meta/meta.dart';
import 'package:path/path.dart' as p;

/// The ignored shipped files of a mark: the files the app ships whose text
/// the check of the shipped files reads, that git ignored when the mark
/// was taken, each with a digest of what it held then.
///
/// Git names no change of a file that an ignore file hides, and a shipped
/// file is often one: the `.env` of a declared directory that a package
/// of environment values reads. The gate compares the shipped files git
/// ignores now with these: one whose digest differs, or that the mark does
/// not hold, is a changed file, so that the project-file checks judge it
/// and a secret the change wrote into it is handed over. One that holds
/// what it held stays out.
///
/// It is one part of a mark of the project, kept as one entry of the file
/// of the mark, taken once with the ignored Dart files and never updated.
/// A mark has none when it was taken outside a repository, by an earlier
/// release or where `secret_in_shipped_file` was off: no file git ignores
/// is then a changed file. Git is asked once for all of them, whatever
/// their number.
@immutable
final class IgnoredShippedFiles {
  /// Creates the ignored shipped files whose digests, by their paths
  /// relative to the project root with forward slashes, are [digests].
  IgnoredShippedFiles(Map<String, String> digests)
    : digests = Map.unmodifiable(digests);

  /// The files of [paths], each a shipped file by its path relative to the
  /// directory [git] runs in, the project root, that git ignores now, each
  /// with the digest of what it holds; a file that cannot be read is none.
  ///
  /// Throws a `GitFailure` when git does not say.
  factory IgnoredShippedFiles.among(List<String> paths, Git git) =>
      IgnoredShippedFiles({
        for (final path in ignoredAmong(paths, git))
          path: ?_digestOf(p.join(git.directory, path)),
      });

  /// The name of the entry of a mark that holds the ignored shipped files.
  static const entry = 'ignoredShippedFiles';

  /// The ignored shipped files that [state], the entries of a mark, keep,
  /// or `null` when they keep none.
  ///
  /// Throws what [MarkEntries.notA] gives when the entry is no map of
  /// paths to digests.
  static IgnoredShippedFiles? of(MarkEntries<Object?> state) =>
      switch (state[entry]) {
        null => null,
        final Map<String, Object?> files
            when files.values.every((digest) => digest is String) =>
          IgnoredShippedFiles(files.cast<String, String>()),
        _ => throw state.notA(entry, 'a map of ignored shipped files'),
      };

  /// The digests of the files, by their paths.
  final Map<String, String> digests;

  /// The files of these that differ from [then], those of a mark: each
  /// whose digest is another, and each that [then] does not hold.
  List<String> changedSince(IgnoredShippedFiles then) => [
    for (final MapEntry(key: path, value: digest) in digests.entries)
      if (then.digests[path] != digest) path,
  ]..sort();

  /// [state], the entries of a mark, with these files as its ignored
  /// shipped files, in the order of their paths.
  Holder storedIn<Holder>(MarkEntries<Holder> state) => state.withEntry(entry, {
    for (final path in digests.keys.toList()..sort()) path: digests[path],
  });

  /// The paths of [paths] that git ignores, untracked files that an ignore
  /// file hides, asked of git in one call however many they are: for each
  /// directory below the root that holds one of them, the files directly
  /// in it, by a pattern whose directory is read as it is written, and the
  /// files of the root by their paths, so that git reads no directory but
  /// those. A file git names that is none of [paths] is left out.
  ///
  /// Throws a `GitFailure` when git does not say.
  static List<String> ignoredAmong(List<String> paths, Git git) {
    if (paths.isEmpty) return const [];
    final asked = paths.toSet();
    return [
      for (final path in git.records([
        'ls-files',
        '-z',
        '--others',
        '--ignored',
        '--exclude-standard',
        '--',
        ..._patternsOf(asked),
      ]))
        if (asked.contains(path)) path,
    ];
  }

  /// The patterns that name the files of [paths] for git: the files
  /// directly in the directory of each, and a file of the root by its path.
  static Set<String> _patternsOf(Set<String> paths) => {
    for (final path in paths)
      switch (path.lastIndexOf('/')) {
        -1 => ':(literal)$path',
        final slash => ':(glob)${_inGlob(path.substring(0, slash))}/*',
      },
  };

  /// [directory] as a pattern of git's glob magic reads it as written: each
  /// character the pattern would read as a wildcard escaped.
  static String _inGlob(String directory) =>
      directory.replaceAllMapped(_wildcard, (match) => '\\${match[0]}');

  /// A character that git's glob magic reads as a wildcard or an escape.
  static final _wildcard = RegExp(r'[*?[\\]');

  /// The digest of the bytes of the file at [path], or `null` where it
  /// cannot be read or is no regular file, which is never opened.
  static String? _digestOf(String path) {
    if (!isRegularFile(path)) return null;
    try {
      return '${sha256.convert(File(path).readAsBytesSync())}';
    } on FileSystemException {
      // A file that cannot be read holds nothing a check can judge.
      return null;
    }
  }

  @override
  bool operator ==(Object other) =>
      other is IgnoredShippedFiles &&
      other.digests.length == digests.length &&
      digests.entries.every((entry) => other.digests[entry.key] == entry.value);

  @override
  int get hashCode => Object.hashAllUnordered([
    for (final MapEntry(:key, :value) in digests.entries)
      Object.hash(key, value),
  ]);

  @override
  String toString() => 'IgnoredShippedFiles(${digests.length})';
}
