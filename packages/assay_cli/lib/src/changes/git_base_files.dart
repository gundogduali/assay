import 'package:assay_cli/src/changes/changed_files_source.dart';
import 'package:assay_cli/src/changes/git.dart';
import 'package:assay_cli/src/changes/git_differences.dart';
import 'package:assay_cli/src/session/session_base.dart';

/// What a session base holds of the files of a project, read from git,
/// which is only asked and never written to.
///
/// Every path is relative to the project root, with forward slashes, and
/// can lead out of the project to a file elsewhere in the repository. A
/// session base that is no commit holds nothing.
final class GitBaseFiles {
  /// Creates the files of the session base [_base], as [_git] reads them,
  /// the git that runs in the project root.
  GitBaseFiles(this._git, this._base);

  final Git _git;

  final SessionBase _base;

  /// What the file at [path] held at the session base, or `null` when the
  /// session base holds no file there. [path] is relative to the project
  /// root, with forward slashes, and can lead out of the project to a file
  /// elsewhere in the repository.
  BeforeText? textOf(String path) => switch (_entryAt(path)) {
    (:final kind, :final mode, :final name)
        when kind == 'blob' && GitDifferences.isFileMode(mode) =>
      BeforeText(_git.text(['cat-file', 'blob', name])),
    _ => null,
  };

  /// What the options file at [path] was at the session base, or `null`
  /// when the session base holds nothing there: its text; or that it could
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

  /// The entry of the session base at [path], or `null` when it holds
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
