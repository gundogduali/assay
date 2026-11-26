import 'dart:io';

import 'package:assay_cli/src/changes/git.dart';
import 'package:assay_cli/src/mark/mark_entries.dart';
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
/// A mark has none when it was taken outside a repository or by an earlier
/// release: no file git ignores is then a changed file.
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
  /// file hides, each read as it is written: asked for a hundred at a time.
  ///
  /// Throws a `GitFailure` when git does not say.
  static List<String> ignoredAmong(List<String> paths, Git git) => [
    for (var start = 0; start < paths.length; start += _perCall)
      ...git.records([
        'ls-files',
        '-z',
        '--others',
        '--ignored',
        '--exclude-standard',
        '--',
        for (final path in paths.skip(start).take(_perCall)) ':(literal)$path',
      ]),
  ];

  /// How many paths one call of git is given.
  static const _perCall = 100;

  /// The digest of the bytes of the file at [path], or `null` where it
  /// cannot be read.
  static String? _digestOf(String path) {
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
