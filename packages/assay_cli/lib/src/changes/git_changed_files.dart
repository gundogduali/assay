import 'dart:convert';
import 'dart:io';

import 'package:assay_cli/src/baseline/baseline.dart';
import 'package:assay_cli/src/changes/changed_files_source.dart';
import 'package:assay_cli/src/failure_text.dart';
import 'package:assay_cli/src/session/session_base.dart';
import 'package:meta/meta.dart';
import 'package:path/path.dart' as p;

/// How assay runs git.
@immutable
final class GitProgram {
  /// Creates the way to run git: the program [executable], which is the
  /// `git` of the search path unless given, in [environment], which is the
  /// environment of assay's own process unless given.
  const GitProgram({this.executable = 'git', this.environment});

  /// The program that is run.
  final String executable;

  /// The environment git runs in, or `null` for the environment of assay's
  /// own process.
  final Map<String, String>? environment;
}

/// The changed files of a project that is in a git repository, with what
/// they looked like before.
///
/// The change under judgement is what differs between the session base and
/// the working tree, whether it is committed, staged or neither, together
/// with the untracked files that git does not ignore. A file differs by its
/// content: one that was written again as it was, or that only became
/// executable, is not a changed file.
///
/// A repository below the project that is separate from the one the
/// project is in, a submodule or a nested repository, is left out: no file
/// inside it is a changed file. Which of them hold a change is said apart,
/// see [separateRepositoriesWithChanges].
///
/// The source only reads. It never writes to the index, the working tree
/// or a reference of the repository, nor to those of a separate repository
/// below the project.
final class GitChangedFiles implements ChangedFilesSource {
  GitChangedFiles._(this._git, this._projectRoot, this.base);

  /// The source for the project at the directory [projectRoot], or `null`
  /// when git has nothing to say about the project and the caller falls
  /// back to the session ledger.
  ///
  /// [base] is the session base of the session whose change is judged.
  /// Without one, for a session with no recorded session base, it is the
  /// commit that is checked out now.
  ///
  /// There is no source when [projectRoot] is not in the working tree of a
  /// repository, when git cannot be run, and when the repository the
  /// project is in ignores the project's directory: git then knows none of
  /// the project's files. Which repository the project is in is decided by
  /// its directory alone, also when the environment names a repository, as
  /// it does for a program that git itself starts.
  static GitChangedFiles? of(
    String projectRoot, {
    SessionBase? base,
    GitProgram git = const GitProgram(),
  }) {
    final run = _Git(git, projectRoot);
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
    return GitChangedFiles._(run, projectRoot, base ?? _currentCommit(run));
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
        SessionBase.commit(name),
      ),
      _ => null,
    };
  }

  /// The commit that is checked out, as a session base.
  static SessionBase _currentCommit(_Git git) {
    final commit = git.linesIfDone([
      'rev-parse',
      '--verify',
      '--quiet',
      'HEAD^{commit}',
    ]);
    return switch (commit) {
      [final name] => SessionBase.commit(name),
      _ => const SessionBase.noCommit(),
    };
  }

  final _Git _git;

  final String _projectRoot;

  /// The session base the working tree is compared with.
  final SessionBase base;

  /// The most files that one call of git is given by name.
  static const _filesInOneCall = 100;

  @override
  List<String> changedFiles() =>
      _changedPaths().present.where(_isFile).toList()..sort();

  @override
  List<String> deletedFiles() {
    final (:present, :gone) = _changedPaths();
    return {
      ...present.where((path) => !_isFile(path)),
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
  /// that the session base holds: a file that was edited, added or
  /// deleted in it, committed there or not. One that the session base does
  /// not hold was added since, and holds a change with every file in it.
  ///
  /// A nested repository is a directory with a repository of its own that
  /// the outer one does not track, and that git leaves out when it lists
  /// the untracked files. There is no session base for it, so it holds a
  /// change when its working tree differs from the commit that is checked
  /// out in it: a commit made inside it during the session is not seen.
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
      if (_holdsChanges(path, since: before ?? const SessionBase.noCommit())) {
        found.add(path);
      }
    }
    for (final entry in _git.records([
      'ls-files',
      '-z',
      '--others',
      '--exclude-standard',
    ])) {
      // Git names a nested repository as a directory, and nothing in it.
      if (!entry.endsWith('/')) continue;
      final path = entry.substring(0, entry.length - 1);
      if (_holdsChanges(path)) found.add(path);
    }
    return found.toList()..sort();
  }

  /// The commit of the submodule at [path] that [commit] holds, as a
  /// session base, or `null` when [commit] holds no submodule there.
  SessionBase? _repositoryAt(String path, String commit) {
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
      if (isThePath && mode == _repositoryMode) return SessionBase.commit(name);
    }
    return null;
  }

  /// Whether the repository of its own at [path], a path relative to the
  /// project root with forward slashes, holds a change since [since], and
  /// without it since the commit that is checked out there. There is none
  /// where [path] is no root of a working tree: a submodule that is not
  /// checked out is an empty directory.
  bool _holdsChanges(String path, {SessionBase? since}) {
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

  /// The paths that differ between the session base and the working tree:
  /// those git names as there, and those it names as gone.
  ({Set<String> present, Set<String> gone}) _changedPaths() {
    const untracked = ['--others', '--exclude-standard'];
    final commit = base.commit;
    if (commit == null) {
      // Nothing existed before: every file git tracks is a changed file.
      return (
        present: _git.records([
          'ls-files',
          '-z',
          '--cached',
          ...untracked,
        ]).toSet(),
        gone: const {},
      );
    }
    final (:differing, :gone) = _differingFrom(commit);
    return (
      present: {
        ...differing,
        ..._git.records(['ls-files', '-z', ...untracked]),
      },
      gone: gone.toSet(),
    );
  }

  /// What the file at [file] held at the session base, and none for a file
  /// that did not exist there.
  @override
  BeforeState beforeStateOf(String file) {
    final path = pathInsideProject(file);
    final commit = base.commit;
    if (commit == null) return const NoBeforeState();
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
      final isTheFile = entry.substring(entry.indexOf('\t') + 1) == path;
      if (isTheFile && kind == 'blob' && _isFileMode(mode)) {
        return BeforeText(_git.text(['cat-file', 'blob', name]));
      }
    }
    return const NoBeforeState();
  }

  /// The baseline file at the session base, and none where there was no
  /// baseline file.
  @override
  BeforeState baselineBefore() => beforeStateOf(Baseline.fileName);

  /// What the options file held at the session base where it is a file of
  /// the project. Of a file outside the project git holds nothing.
  @override
  BeforeState optionsFileBefore(Uri address, {required String? file}) =>
      file == null ? const UnknownBeforeState() : beforeStateOf(file);

  /// The files of the project that git tracks and whose content in the
  /// working tree is not their content at [commit], and apart from them
  /// those that are gone from the working tree.
  ///
  /// The comparison is the one of git's own that reads the index and never
  /// writes it. It names a file that was written again as it was, because
  /// the index no longer knows what is in the file; each of those is
  /// compared by its content here.
  ({List<String> differing, List<String> gone}) _differingFrom(String commit) {
    final records = _git.records([
      'diff-index',
      '-z',
      '--no-renames',
      '--relative',
      '--ignore-submodules=all',
      commit,
      '--',
    ]);
    final differing = <String>[];
    final gone = <String>[];
    // By its path, the content at the commit of each file whose content in
    // the working tree git did not look at.
    final unread = <String, String>{};
    for (var index = 0; index + 1 < records.length; index += 2) {
      final path = records[index + 1];
      final [modeBefore, modeNow, before, now, status] = records[index]
          .substring(1)
          .split(' ');
      if (status == 'D') {
        gone.add(path);
        continue;
      }
      final bothFiles = _isFileMode(modeBefore) && _isFileMode(modeNow);
      if (bothFiles && _isNoObject(now)) {
        unread[path] = before;
      } else if (_isNoObject(now) || before != now) {
        differing.add(path);
      }
    }
    final paths = unread.keys.where(_isFile).toList();
    for (var start = 0; start < paths.length; start += _filesInOneCall) {
      final some = paths.skip(start).take(_filesInOneCall).toList();
      final names = _git.lines(['hash-object', '--', ...some]);
      for (final (index, path) in some.indexed) {
        if (names[index] != unread[path]) differing.add(path);
      }
    }
    return (differing: differing, gone: gone);
  }

  /// Whether [mode], the mode git keeps for an entry, is that of a file
  /// with content of its own: not of a link and not of another repository.
  static bool _isFileMode(String mode) => mode.startsWith('100');

  /// Whether [name] is the name git writes where it has no object.
  static bool _isNoObject(String name) => name.replaceAll('0', '').isEmpty;

  /// Whether there is a file at [path], a path relative to the project
  /// root with forward slashes.
  bool _isFile(String path) => FileSystemEntity.isFileSync(
    p.joinAll([_projectRoot, ...p.posix.split(path)]),
  );
}

/// Git, run in one directory, whatever repository the environment names.
final class _Git {
  _Git(GitProgram program, this._directory)
    : _executable = program.executable,
      _environment = {
        for (final MapEntry(:key, :value)
            in (program.environment ?? Platform.environment).entries)
          if (!_namesTheRepository.contains(key.toUpperCase())) key: value,
      };

  _Git._(this._executable, this._directory, this._environment);

  /// The same git, run in [directory].
  _Git inDirectory(String directory) =>
      _Git._(_executable, directory, _environment);

  /// The variables of the environment that tell git which repository it
  /// works on, and where in it. Git sets them for a program that it starts
  /// itself, such as a hook.
  static const _namesTheRepository = {
    'GIT_DIR',
    'GIT_WORK_TREE',
    'GIT_IMPLICIT_WORK_TREE',
    'GIT_INDEX_FILE',
    'GIT_OBJECT_DIRECTORY',
    'GIT_ALTERNATE_OBJECT_DIRECTORIES',
    'GIT_COMMON_DIR',
    'GIT_PREFIX',
  };

  final String _executable;
  final String _directory;
  final Map<String, String> _environment;

  /// What git wrote when run with [arguments]: the texts that each end
  /// with a zero byte.
  ///
  /// Throws a [GitFailure] when git does not do it.
  List<String> records(List<String> arguments) =>
      text(arguments).split('\x00')..removeLast();

  /// What git wrote when run with [arguments], line by line.
  ///
  /// Throws a [GitFailure] when git does not do it.
  List<String> lines(List<String> arguments) =>
      const LineSplitter().convert(text(arguments));

  /// What git wrote when run with [arguments], line by line, or `null`
  /// when git cannot be run or does not do it.
  List<String>? linesIfDone(List<String> arguments) {
    final run = _run(arguments);
    return run == null || run.exitCode != 0
        ? null
        : const LineSplitter().convert(_decoded(run.stdout));
  }

  /// What git wrote when run with [arguments].
  ///
  /// Throws a [GitFailure] when git does not do it.
  String text(List<String> arguments) {
    final run = _run(arguments);
    if (run != null && run.exitCode == 0) return _decoded(run.stdout);
    final why = run == null
        ? 'it could not be started'
        : 'it ended with the exit code ${run.exitCode}'
              '${_said(_decoded(run.stderr))}';
    throw GitFailure(
      'The changed files cannot be read from git: '
      '`$_executable ${arguments.join(' ')}` in `$_directory` did not run '
      'as expected, $why.',
    );
  }

  /// Runs git with [arguments], or returns `null` when it cannot be
  /// started.
  ProcessResult? _run(List<String> arguments) {
    try {
      return Process.runSync(
        _executable,
        arguments,
        workingDirectory: _directory,
        environment: _environment,
        includeParentEnvironment: false,
        stdoutEncoding: null,
        stderrEncoding: null,
      );
    } on ProcessException {
      return null;
    }
  }

  /// The text of [bytes], which a program wrote. A file name or a file
  /// that is not text is read as far as it is.
  static String _decoded(Object? bytes) => switch (bytes) {
    final List<int> bytes => utf8.decode(bytes, allowMalformed: true),
    _ => '',
  };

  /// What git said when it failed, as the end of a sentence: the first
  /// line of [text], or nothing where it said nothing.
  static String _said(String text) {
    final line = firstLineOf(text);
    return line.isEmpty ? '' : ' and said: $line';
  }
}

/// Git did not answer a question about the changed files. It is never
/// taken for an answer: no changed files would be a judgement of nothing.
@immutable
final class GitFailure implements Exception {
  /// Creates the failure that [message] describes.
  const GitFailure(this.message);

  /// What git was asked, where, and what it said.
  final String message;

  @override
  String toString() => message;
}
