import 'dart:io';

import 'package:assay_cli/src/baseline/baseline.dart';
import 'package:assay_cli/src/changes/changed_files_source.dart';
import 'package:assay_cli/src/changes/git.dart';
import 'package:assay_cli/src/changes/git_base_files.dart';
import 'package:assay_cli/src/changes/git_differences.dart';
import 'package:assay_cli/src/changes/git_program.dart';
import 'package:assay_cli/src/changes/standing_ignores.dart';
import 'package:assay_cli/src/mark/change_base.dart';
import 'package:path/path.dart' as p;

/// The changed files of a project that is in a git repository, with what
/// they looked like before.
///
/// The change under judgement is what differs between the change base and
/// the working tree, whether it is committed, staged or neither, together
/// with the untracked files that git does not ignore. A file differs by its
/// content: one that was written again as it was, or that only became
/// executable, is not a changed file.
///
/// What was hidden from git since the mark was taken is part of the
/// change all the same. A file whose entry of the index is marked
/// so that git does not look at it is compared by its content, see
/// [GitDifferences]. And a Dart file that an ignore file hides is a
/// changed file unless it was ignored already when the mark was taken, see
/// [StandingIgnores].
///
/// A repository below the project that is separate from the one the
/// project is in, a submodule or a nested repository, is left out: no file
/// inside it is a changed file. Which of them hold a change is said apart,
/// see [separateRepositoriesWithChanges].
///
/// The source only reads. It never writes to the index, the working tree
/// or a reference of the repository, nor to those of a separate repository
/// below the project.
///
/// A source is the source of one judgement. It asks git once what differs
/// from the change base, the first time it is asked for the changed files
/// or for those the change took away, and gives both from that answer;
/// what changes in the working tree afterwards is for the source of the
/// next judgement to find.
final class GitChangedFiles implements ChangedFilesSource {
  GitChangedFiles._(this._git, this._projectRoot, this.base, [this._standing]);

  /// The source for the project at the directory [projectRoot], or `null`
  /// when git has nothing to say about the project.
  ///
  /// [base] is the change base of the change that is judged: the commit of
  /// a mark, or a commit given by name. Without one it is the commit that
  /// is checked out now, which is what a judgement since nothing else
  /// compares with, and what a mark takes for its change base.
  ///
  /// [standing] says which Dart files git ignored when the mark was taken,
  /// and which shipped files with what text. Without it no file that git
  /// ignores is a changed file.
  ///
  /// There is no source when [projectRoot] is not in the working tree of a
  /// repository, when git cannot be run, and when the repository the
  /// project is in ignores the project's directory: git then knows none of
  /// the project's files. Which repository the project is in is decided by
  /// its directory alone, also when the environment names a repository, as
  /// it does for a program that git itself starts.
  static GitChangedFiles? of(
    String projectRoot, {
    ChangeBase? base,
    GitProgram git = const GitProgram(),
    StandingIgnores? standing,
  }) {
    final run = Git(git, projectRoot);
    final place = run.linesIfDone([
      'rev-parse',
      '--is-inside-work-tree',
      '--show-cdup',
    ]);
    if (place == null || place.firstOrNull != 'true') return null;
    final isBelowTheRoot = place.length > 1 && place[1].isNotEmpty;
    if (isBelowTheRoot &&
        run.linesIfDone(['check-ignore', '--quiet', '--', '.']) != null) {
      return null;
    }
    return GitChangedFiles._(
      run,
      projectRoot,
      base ?? _currentCommit(run),
      standing,
    );
  }

  /// The source for the project at the directory [projectRoot] whose base
  /// is the commit before the one that is checked out, its first parent:
  /// what the project judgement of the gate compares the baseline with.
  ///
  /// There is none where [of] has none, and where the commit that is
  /// checked out has no commit before it that git can read: it is the
  /// first commit of the repository, there is no commit yet, or the
  /// repository is a clone that holds no earlier commit.
  static GitChangedFiles? ofPreviousCommit(
    String projectRoot, {
    GitProgram git = const GitProgram(),
  }) {
    final current = of(projectRoot, git: git);
    if (current == null) return null;
    final previous = current._git.linesIfDone([
      'rev-parse',
      '--verify',
      '--quiet',
      'HEAD~1^{commit}',
    ]);
    return switch (previous) {
      [final name] => GitChangedFiles._(
        current._git,
        projectRoot,
        ChangeBase.commit(name),
      ),
      _ => null,
    };
  }

  /// The commit that is checked out, as a change base.
  static ChangeBase _currentCommit(Git git) {
    final commit = git.linesIfDone([
      'rev-parse',
      '--verify',
      '--quiet',
      'HEAD^{commit}',
    ]);
    return switch (commit) {
      [final name] => ChangeBase.commit(name),
      _ => const ChangeBase.noCommit(),
    };
  }

  final Git _git;

  final String _projectRoot;

  /// The change base the working tree is compared with.
  final ChangeBase base;

  final StandingIgnores? _standing;

  @override
  List<String> changedFiles() =>
      _changed.present.where(_isFile).toList()..sort();

  /// The files the change took away. A path that git names as there, as
  /// one that differs or is untracked, is among them only when nothing is
  /// there at all: a link to a directory and a repository nested in the
  /// project are new, and were never files that could be deleted. They
  /// are no changed files either, since there is no file to judge.
  @override
  List<String> deletedFiles() {
    final (:present, :gone) = _changed;
    return {
      ...present.where(_isNothing),
      // A file that git no longer tracks and that is still there was not
      // deleted: it is a changed file when git names it as untracked, and
      // else none.
      ...gone.where((path) => !_isFile(path)),
    }.toList()..sort();
  }

  /// The submodules and the nested repositories below the project in which
  /// something changed.
  ///
  /// A submodule is an entry of the index that stands for a repository. It
  /// holds a change when its working tree differs from the commit of it
  /// that the change base holds: a file that was edited, added or
  /// deleted in it, committed there or not. One that the change base does
  /// not hold was added since, and holds a change with every file in it.
  ///
  /// A nested repository is a directory with a repository of its own that
  /// the outer one does not track, and that git leaves out when it lists
  /// the untracked files. There is no change base for it, so it holds a
  /// change when its working tree differs from the commit that is checked
  /// out in it: a commit made inside it during the change is not seen.
  ///
  /// Each is asked as the project itself is, with the same commands, which
  /// only read. A repository that does not answer is taken to hold a
  /// change: it is named rather than passed over.
  @override
  List<String> separateRepositoriesWithChanges() {
    final commit = base.commit;
    final found = <String>{};
    for (final entry in _git.records(['ls-files', '-z', '--stage'])) {
      final tab = entry.indexOf('\t');
      if (entry.substring(0, tab).split(' ').first != _repositoryMode) continue;
      final path = entry.substring(tab + 1);
      final before = commit == null ? null : _repositoryAt(path, commit);
      if (_holdsChanges(path, since: before ?? const ChangeBase.noCommit())) {
        found.add(path);
      }
    }
    for (final entry in _untracked) {
      // Git names a nested repository as a directory, and nothing in it.
      if (!entry.endsWith('/')) continue;
      final path = entry.substring(0, entry.length - 1);
      if (_holdsChanges(path)) found.add(path);
    }
    return found.toList()..sort();
  }

  /// The commit of the submodule at [path] that [commit] holds, as a
  /// change base, or `null` when [commit] holds no submodule there.
  ChangeBase? _repositoryAt(String path, String commit) {
    final entries = _git.records([
      '--literal-pathspecs',
      'ls-tree',
      '-z',
      commit,
      '--',
      path,
    ]);
    for (final entry in entries) {
      final [mode, _, name] = entry
          .substring(0, entry.indexOf('\t'))
          .split(' ');
      final isThePath = entry.substring(entry.indexOf('\t') + 1) == path;
      if (isThePath && mode == _repositoryMode) return ChangeBase.commit(name);
    }
    return null;
  }

  /// Whether the repository of its own at [path], a path relative to the
  /// project root with forward slashes, holds a change since [since], and
  /// without it since the commit that is checked out there. There is none
  /// where [path] is no root of a working tree: a submodule that is not
  /// checked out is an empty directory.
  bool _holdsChanges(String path, {ChangeBase? since}) {
    final directory = p.joinAll([_projectRoot, ...p.posix.split(path)]);
    final git = _git.inDirectory(directory);
    final place = git.linesIfDone([
      'rev-parse',
      '--is-inside-work-tree',
      '--show-cdup',
    ]);
    final isRoot =
        place != null &&
        place.firstOrNull == 'true' &&
        place.skip(1).every((line) => line.isEmpty);
    if (!isRoot) return false;
    final source = GitChangedFiles._(
      git,
      directory,
      since ?? _currentCommit(git),
    );
    try {
      return source.changedFiles().isNotEmpty ||
          source.deletedFiles().isNotEmpty ||
          source.separateRepositoriesWithChanges().isNotEmpty;
    } on GitFailure {
      return true;
    }
  }

  /// The mode git keeps for an entry that stands for another repository.
  static const _repositoryMode = '160000';

  /// The paths that differ between the change base and the working tree:
  /// those git names as there, with the Dart files that an ignore file
  /// hides since the mark was taken and the shipped files it hides that
  /// differ from the mark, and those git names as gone.
  ({Set<String> present, Set<String> gone}) _changedPaths() {
    final commit = base.commit;
    if (commit == null) {
      // Nothing existed before: every file git tracks is a changed file.
      return (
        present: {
          ..._git.records(['ls-files', '-z', '--cached', ..._untrackedFiles]),
          ...?_standing?.changedNow(_git),
        },
        gone: const {},
      );
    }
    final (:differing, :gone) = GitDifferences(_git, _projectRoot).from(commit);
    return (
      present: {...differing, ..._untracked, ...?_standing?.changedNow(_git)},
      gone: gone.toSet(),
    );
  }

  /// What [_changedPaths] gave the first time it was asked for: git is
  /// asked once for the changed files and for the deleted ones.
  late final ({Set<String> present, Set<String> gone}) _changed =
      _changedPaths();

  /// What git names as untracked and does not ignore, a nested repository
  /// as its directory with a slash behind it: asked once, for the changed
  /// files and for the separate repositories.
  late final List<String> _untracked = _git.records([
    'ls-files',
    '-z',
    ..._untrackedFiles,
  ]);

  /// How git is asked for the untracked files it does not ignore.
  static const _untrackedFiles = ['--others', '--exclude-standard'];

  /// The Dart files of the project that git ignores now, of which
  /// [isSource] says that they are source of the project, and without it
  /// every one: see [ignoredDartFilesOf]. It is what a mark keeps of the
  /// moment it is taken.
  ///
  /// Throws a [GitFailure] when git does not say.
  List<String> ignoredDartFiles({bool Function(String file)? isSource}) =>
      ignoredDartFilesOf(_git, isSource: isSource);

  /// What the file at [file] held at the change base, and none for a file
  /// that did not exist there. A file that git takes for renamed since then
  /// held what the file it was renamed from held there (see
  /// [GitBaseFiles.textsOf]): a file that only moved holds nothing new.
  @override
  BeforeState beforeStateOf(String file) =>
      beforeStatesOf([file])[file] ?? const NoBeforeState();

  /// What each file at [files] held at the change base, as [beforeStateOf]
  /// gives it: read for every hundred files at once.
  @override
  Map<String, BeforeState> beforeStatesOf(List<String> files) {
    final paths = {for (final file in files) file: pathInsideProject(file)};
    final texts = _atTheBase.textsOf({...paths.values}.toList());
    return {
      for (final MapEntry(key: file, value: path) in paths.entries)
        file: texts[path] ?? const NoBeforeState(),
    };
  }

  /// What the change base holds, at a path relative to the project root.
  late final GitBaseFiles _atTheBase = GitBaseFiles(_git, base);

  /// The baseline file at the change base, and none where there was no
  /// baseline file. A file renamed to the baseline file's name was no
  /// baseline then.
  @override
  BeforeState baselineBefore() =>
      _atTheBase.textOf(Baseline.fileName) ?? const NoBeforeState();

  /// What the options file held at the change base where the repository
  /// holds it: a file of the project, or one above the project and inside
  /// the repository, such as the options file of the whole repository
  /// that a project below its root includes.
  ///
  /// A file above the project that the change base does not hold is not
  /// known, like a file outside the repository and an address that is of
  /// no file: git has nothing to say of a file it does not track there,
  /// and the file is then taken as it is now.
  ///
  /// An options file is text in UTF-8 or it cannot be read, at the change
  /// base as now: where the change base holds a file there that is no
  /// such text, or a directory of that name, it could not be read.
  @override
  BeforeState optionsFileBefore(Uri address, {required String? file}) {
    // A path that does not start at the project root leads to another
    // drive, where the repository is not.
    if (file == null || p.isAbsolute(file)) return const UnknownBeforeState();
    final path = p.posix.normalize(file);
    final stepsOut = p.posix.split(path).takeWhile((part) => part == '..');
    if (stepsOut.isEmpty) {
      return _atTheBase.optionsOf(pathInsideProject(file)) ??
          const NoBeforeState();
    }
    final isInTheRepository = stepsOut.length <= _directoriesBelowTheTop;
    return (isInTheRepository ? _atTheBase.optionsOf(path) : null) ??
        const UnknownBeforeState();
  }

  /// How many directories the project root lies below the top of the
  /// working tree of its repository.
  late final int _directoriesBelowTheTop = p.posix
      .split(_git.lines(['rev-parse', '--show-cdup']).firstOrNull ?? '')
      .where((part) => part == '..')
      .length;

  /// Whether there is a file at [path], a path relative to the project
  /// root with forward slashes.
  bool _isFile(String path) => FileSystemEntity.isFileSync(
    p.joinAll([_projectRoot, ...p.posix.split(path)]),
  );

  /// Whether there is nothing at [path], a path relative to the project
  /// root with forward slashes: no file, no directory, and no link either,
  /// wherever it leads.
  bool _isNothing(String path) =>
      FileSystemEntity.typeSync(
        p.joinAll([_projectRoot, ...p.posix.split(path)]),
        followLinks: false,
      ) ==
      FileSystemEntityType.notFound;
}
