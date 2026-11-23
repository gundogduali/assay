import 'dart:io';

import 'package:assay_cli/src/changes/git.dart';
import 'package:path/path.dart' as p;

/// The files of a project that git tracks and that differ between a commit
/// and the working tree, by their content.
///
/// Git is asked with the comparison of its own that reads the index and
/// never writes it. Two things it says are not taken as they are. It names
/// a file that was written again as it was, because the index no longer
/// knows what is in the file. And it does not look at a file whose entry of
/// the index is marked "assume unchanged" or "skip worktree": whatever such
/// a file holds, git takes it for what the index holds. Each of those files
/// is compared by its content here, so that a mark on the index hides no
/// change.
final class GitDifferences {
  /// Creates the differences of the project at the directory
  /// [_projectRoot], which [_git] runs in.
  GitDifferences(this._git, this._projectRoot);

  final Git _git;

  final String _projectRoot;

  /// The most files that one call of git is given by name.
  static const _filesInOneCall = 100;

  /// The files whose content in the working tree is not their content at
  /// [commit], and apart from them those that are gone from the working
  /// tree. Each is named by its path relative to the project root, with
  /// forward slashes.
  ///
  /// Throws a `GitFailure` when git does not say.
  ({List<String> differing, List<String> gone}) from(String commit) {
    final records = _git.records([
      'diff-index',
      '-z',
      '--no-renames',
      '--relative',
      '--ignore-submodules=all',
      commit,
      '--',
    ]);
    // By its path, the content at the commit of each file whose content in
    // the working tree git did not look at.
    final unread = _heldAt(commit, _notLookedAt());
    final differing = <String>[];
    final gone = <String>[];
    for (var index = 0; index + 1 < records.length; index += 2) {
      final path = records[index + 1];
      final [modeBefore, modeNow, before, now, status] = records[index]
          .substring(1)
          .split(' ');
      final bothFiles = isFileMode(modeBefore) && isFileMode(modeNow);
      if (unread.containsKey(path)) {
        // What git says of a file it did not look at says nothing.
      } else if (status == 'D') {
        gone.add(path);
      } else if (bothFiles && _isNoObject(now)) {
        unread[path] = before;
      } else if (_isNoObject(now) || before != now) {
        differing.add(path);
      }
    }
    return (
      differing: [...differing, ..._differingByContent(unread)],
      gone: gone,
    );
  }

  /// The files of the project that are there and whose entry of the index
  /// carries a mark by which git does not look at the file: "assume
  /// unchanged" or "skip worktree".
  ///
  /// A marked file that is not there is left to what git says of it: a
  /// checkout that holds a part of the repository marks every file it
  /// leaves out, and none of those was deleted.
  Set<String> _notLookedAt() => {
    for (final record in _git.records(['ls-files', '-z', '-v']))
      if (_isMarked(record.substring(0, 1)))
        if (record.substring(2) case final path when _isFile(path)) path,
  };

  /// Whether [tag], the letter git puts before an entry of the index, says
  /// that the entry is marked: a lower-case letter for "assume unchanged",
  /// and `S` for "skip worktree".
  static bool _isMarked(String tag) => tag == 'S' || tag != tag.toUpperCase();

  /// By its path, the content at [commit] of each of [files] that [commit]
  /// holds as a file with content of its own: the name git gives the
  /// content. A file that [commit] does not hold as such is not among
  /// them, and is left to what git says of it.
  Map<String, String> _heldAt(String commit, Set<String> files) {
    final held = <String, String>{};
    final paths = files.toList();
    for (var start = 0; start < paths.length; start += _filesInOneCall) {
      final entries = _git.records([
        '--literal-pathspecs',
        'ls-tree',
        '-z',
        commit,
        '--',
        ...paths.skip(start).take(_filesInOneCall),
      ]);
      for (final entry in entries) {
        final tab = entry.indexOf('\t');
        final [mode, kind, name] = entry.substring(0, tab).split(' ');
        final path = entry.substring(tab + 1);
        if (kind == 'blob' && isFileMode(mode) && files.contains(path)) {
          held[path] = name;
        }
      }
    }
    return held;
  }

  /// Of the files of [unread], those whose content in the working tree is
  /// not what [unread] says it was, by the path of each: the content is
  /// compared by the name git gives it. A path that is no file any more is
  /// left out.
  List<String> _differingByContent(Map<String, String> unread) {
    final differing = <String>[];
    final paths = unread.keys.where(_isFile).toList();
    for (var start = 0; start < paths.length; start += _filesInOneCall) {
      final some = paths.skip(start).take(_filesInOneCall).toList();
      final names = _git.lines(['hash-object', '--', ...some]);
      for (final (index, path) in some.indexed) {
        if (names[index] != unread[path]) differing.add(path);
      }
    }
    return differing;
  }

  /// Whether [mode], the mode git keeps for an entry, is that of a file
  /// with content of its own: not of a link and not of another repository.
  static bool isFileMode(String mode) => mode.startsWith('100');

  /// Whether [name] is the name git writes where it has no object.
  static bool _isNoObject(String name) => name.replaceAll('0', '').isEmpty;

  /// Whether there is a file at [path], a path relative to the project
  /// root with forward slashes.
  bool _isFile(String path) => FileSystemEntity.isFileSync(
    p.joinAll([_projectRoot, ...p.posix.split(path)]),
  );
}
