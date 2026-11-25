import 'dart:convert';
import 'dart:math';

import 'package:assay_cli/src/changes/changed_files_source.dart';
import 'package:assay_cli/src/changes/git.dart';
import 'package:assay_cli/src/changes/git_differences.dart';
import 'package:assay_cli/src/mark/change_base.dart';

/// What a change base holds of the files of a project, read from git,
/// which is only asked and never written to.
///
/// Every path is relative to the project root, with forward slashes, and
/// can lead out of the project to a file elsewhere in the repository. A
/// change base that is no commit holds nothing.
final class GitBaseFiles {
  /// Creates the files of the change base [_base], as [_git] reads them,
  /// the git that runs in the project root.
  GitBaseFiles(this._git, this._base);

  final Git _git;

  final ChangeBase _base;

  /// What the file at [path] held at the change base, or `null` when the
  /// change base holds no file there. [path] is relative to the project
  /// root, with forward slashes, and can lead out of the project to a file
  /// elsewhere in the repository.
  BeforeText? textOf(String path) => switch (_entryAt(path)) {
    (:final kind, :final mode, :final name)
        when kind == 'blob' && GitDifferences.isFileMode(mode) =>
      BeforeText(_git.text(['cat-file', 'blob', name])),
    _ => null,
  };

  /// What each file at [paths] held at the change base, by its path, and
  /// none for a path where the change base holds no file and no file that
  /// was renamed to it since: what [textOf] gives of each, read for many
  /// files at once, and for a file that git takes for renamed since the
  /// change base what the file it was renamed from held, so that a file
  /// that only moved holds nothing new.
  ///
  /// Git is run twice for every hundred paths, and not twice for each: it
  /// names the object and the size of each file, and then writes the
  /// objects one after another, which their sizes split. It is asked for
  /// the renames since the change base once, and only where the change
  /// base holds no file at a path asked for (see [_renameSources]).
  Map<String, BeforeText> textsOf(List<String> paths) {
    final commit = _base.commit;
    if (commit == null) return const {};
    final texts = _textsIn(commit, paths);
    final sources = {
      for (final path in paths)
        if (!texts.containsKey(path)) path: ?_renameSources[path],
    };
    if (sources.isEmpty) return texts;
    final renamed = _textsIn(commit, {...sources.values}.toList());
    return {
      ...texts,
      for (final MapEntry(key: path, value: source) in sources.entries)
        path: ?renamed[source],
    };
  }

  /// What each file at [paths] held at [commit], by its path, for every
  /// hundred paths at once.
  Map<String, BeforeText> _textsIn(String commit, List<String> paths) => {
    for (var start = 0; start < paths.length; start += _paths)
      ..._textsAt(
        commit,
        paths.sublist(start, min(start + _paths, paths.length)),
      ),
  };

  /// By the path each has now, the file that git takes each file of the
  /// working tree to be renamed from since the change base: one the index
  /// holds at a path the change base does not, whose content is alike
  /// enough to that of a file the change base holds and the working tree
  /// does not. A file moved by `git mv`, or by a commit since the change
  /// base, is renamed so, also where it was edited besides; one moved
  /// without git, which git does not track yet, is not.
  ///
  /// Git is asked once, by the comparison of its own that finds renames,
  /// the first time a path is asked for that the change base does not
  /// hold.
  late final Map<String, String> _renameSources = _renamesSince(_base.commit);

  Map<String, String> _renamesSince(String? commit) {
    if (commit == null) return const {};
    final records = _git.records([
      'diff-index',
      '-z',
      '-M',
      '--diff-filter=R',
      '--name-status',
      '--relative',
      '--ignore-submodules=all',
      commit,
      '--',
    ]);
    // Each rename is its status, the path before and the path now.
    return {
      for (
        var index = 0;
        index + _now < records.length;
        index += _recordsOfARename
      )
        records[index + _now]: records[index + _before],
    };
  }

  /// Where the path before and the path now are among the records git
  /// writes of a rename, after its status, and how many records it writes.
  static const _before = 1;
  static const _now = 2;
  static const _recordsOfARename = 3;

  /// How many paths one run of git is given, so that its command line
  /// stays short on every system.
  static const _paths = 100;

  /// What each file at [paths] held at [commit], as [textsOf] gives it.
  Map<String, BeforeText> _textsAt(String commit, List<String> paths) {
    final wanted = paths.toSet();
    final files = [
      for (final entry in _git.records([
        '--literal-pathspecs',
        'ls-tree',
        '-z',
        '--long',
        commit,
        '--',
        ...paths,
      ]))
        ?_fileOf(entry),
    ].where((file) => wanted.contains(file.path)).toList();
    if (files.isEmpty) return const {};
    final written = _git.bytes([
      'show',
      '--no-textconv',
      for (final file in files) file.name,
    ]);
    final sizes = files.fold(0, (sum, file) => sum + file.size);
    // Git wrote something else than the files one after another.
    if (written.length != sizes) {
      return {for (final file in files) file.path: ?textOf(file.path)};
    }
    var start = 0;
    return {
      for (final file in files)
        file.path: BeforeText(
          utf8.decode(
            written.sublist(start, start += file.size),
            allowMalformed: true,
          ),
        ),
    };
  }

  /// The file that [entry], an entry of `ls-tree --long`, names, or `null`
  /// for an entry of anything else: its path, the name of its object and
  /// its size in bytes.
  static ({String path, String name, int size})? _fileOf(String entry) {
    final tab = entry.indexOf('\t');
    final [mode, kind, name, size] = entry
        .substring(0, tab)
        .split(' ')
        .where((part) => part.isNotEmpty)
        .toList();
    return kind == 'blob' && GitDifferences.isFileMode(mode)
        ? (path: entry.substring(tab + 1), name: name, size: int.parse(size))
        : null;
  }

  /// What the options file at [path] was at the change base, or `null`
  /// when the change base holds nothing there: its text; or that it could
  /// not be read, for a file that is not text in UTF-8 and for a directory
  /// of its name, neither of which the configuration reader could read.
  BeforeState? optionsOf(String path) => switch (_entryAt(path)) {
    null => null,
    (:final kind, :final mode, :final name)
        when kind == 'blob' && GitDifferences.isFileMode(mode) =>
      switch (_git.textInUtf8(['cat-file', 'blob', name])) {
        final text? => BeforeText(text),
        null => const UnreadableBeforeState(),
      },
    (:final kind, mode: _, name: _) when kind == 'tree' =>
      const UnreadableBeforeState(),
    _ => null,
  };

  /// The entry of the change base at [path], or `null` when it holds
  /// nothing there: the mode git keeps for it, its kind, which is `blob`
  /// for a file and `tree` for a directory, and the name of its object.
  ({String mode, String kind, String name})? _entryAt(String path) {
    final commit = _base.commit;
    if (commit == null) return null;
    // The path is taken as it is: a name can hold what git would otherwise
    // read as a pattern.
    final entries = _git.records([
      '--literal-pathspecs',
      'ls-tree',
      '-z',
      commit,
      '--',
      path,
    ]);
    for (final entry in entries) {
      final [mode, kind, name] = entry
          .substring(0, entry.indexOf('\t'))
          .split(' ');
      final isThePath = entry.substring(entry.indexOf('\t') + 1) == path;
      if (isThePath) return (mode: mode, kind: kind, name: name);
    }
    return null;
  }
}
