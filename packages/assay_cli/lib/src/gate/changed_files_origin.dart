import 'dart:io';

import 'package:assay_cli/src/changes/changed_files_source.dart';
import 'package:assay_cli/src/changes/git_changed_files.dart';
import 'package:assay_cli/src/changes/git_program.dart';
import 'package:assay_cli/src/changes/ledger_changed_files.dart';
import 'package:assay_cli/src/gate/gate_run.dart';
import 'package:assay_cli/src/gate/observed_session.dart';
import 'package:assay_cli/src/project/project.dart';
import 'package:assay_cli/src/reporters/console_style.dart';
import 'package:assay_cli/src/session/session_base.dart';
import 'package:path/path.dart' as p;

/// Where the changed files of a change under judgement come from, in
/// words as well, the middle of a sentence, and what to warn of when it is
/// not where they should.
typedef ChangedFilesOrigin = ({
  ChangedFilesSource source,
  String from,
  String? warning,
});

/// Where the changed files of [session] in [project] come from. [git] is
/// how git is run.
///
/// They come from git where the project is in a repository: what differs
/// from the session base of [session], and from the commit that is checked
/// out where there is no session base. Where git has nothing to say about
/// the project, and had nothing to say when the session was first
/// observed, they come from the session ledger of [session].
///
/// Throws a [NoChangeToJudge] when nothing says what the change is, and a
/// [GitFailure] when git has nothing to say about the project of a session
/// that has a session base: git answered for the session before, and the
/// session ledger is not taken in its place.
ChangedFilesOrigin changedFilesOriginOf(
  Project project,
  ObservedSession? session, {
  required GitProgram git,
}) {
  final sessionBase = session?.observation.base;
  final fromGit = GitChangedFiles.of(project.root, base: sessionBase, git: git);
  if (fromGit != null) {
    return (
      source: fromGit,
      from: _fromGit(fromGit.base.commit, sessionBase, session?.id),
      warning: null,
    );
  }
  final repository = _repositoryAbove(project.root);
  if (session == null) throw _nothingSaysWhatChanged(repository);
  if (sessionBase != null) {
    throw _gitAnswersNoLonger(session.id, sessionBase, repository);
  }
  return _fromTheLedger(project, session.id, repository);
}

/// In words, that the changed files come from git, compared with [commit],
/// what the source from git compares with: the session base [sessionBase]
/// of [session], or the commit that is checked out where there is none.
String _fromGit(String? commit, SessionBase? sessionBase, String? session) {
  final whose = session == null
      ? 'no session is known'
      : 'the session `$session` has no session base';
  return switch ((sessionBase, commit)) {
    (_?, final commit?) =>
      'from git, compared with the session base ${ConsoleStyle.shortCommit(commit)} of '
          'the session `$session`',
    (_?, null) =>
      'from git, in a repository that had no commit when the session '
          '`$session` was first observed, so every file counts as '
          'changed',
    (null, final commit?) =>
      'from git, compared with the commit that is checked out, '
          '${ConsoleStyle.shortCommit(commit)}, as $whose',
    (null, null) =>
      'from git, in a repository with no commit, so every file counts '
          'as changed, as $whose',
  };
}

/// What is thrown where git has nothing to say about the project and no
/// session is known: [repository] is the `.git` the project looks to be
/// in, or `null`.
Exception _nothingSaysWhatChanged(String? repository) {
  if (repository == null) {
    return const NoChangeToJudge(
      'the project is in no git repository, and no session of an agent '
      'was observed in it',
    );
  }
  // Git would say what changed, and does not. Nothing else can.
  return GitFailure(
    'The changed files cannot be read from git: there is a `.git` at '
    '`$repository`, but git has nothing to say about this project, and '
    'no session is known whose session ledger could say instead. '
    '$_seeWhy',
  );
}

/// What is thrown where git has nothing to say about the project of the
/// session [session], which has the session base [sessionBase].
///
/// Git answered when the session was first observed, and the change is
/// what differs from what it gave then. The session ledger knows less than
/// git did, so it would let pass what git would name.
GitFailure _gitAnswersNoLonger(
  String session,
  SessionBase sessionBase,
  String? repository,
) {
  final base = switch (sessionBase.commit) {
    final commit? => 'the session base ${ConsoleStyle.shortCommit(commit)}',
    null => 'a session base in a repository with no commit',
  };
  return GitFailure(
    'The changed files cannot be read from git: the session `$session` '
    'has $base, which git gave when the session was first observed, and '
    'git has nothing to say about this project now, '
    '${repository == null ? 'where there is no `.git` any more' : 'although there is a `.git` at `$repository`'}. '
    'The session ledger does not stand in for it: it does not see a '
    'file that a shell command wrote. $_seeWhy',
  );
}

/// The changed files of the session [session] in [project] as its session
/// ledger gives them, with a warning where the project looks to be in the
/// repository [repository] all the same.
ChangedFilesOrigin _fromTheLedger(
  Project project,
  String session,
  String? repository,
) {
  final ledger = 'the session ledger of the session `$session`';
  return (
    source: LedgerChangedFiles.of(project.root, session: session),
    from: repository == null
        ? 'from $ledger, as the project is in no git repository'
        : 'from $ledger, as git has nothing to say about the project '
              'although there is a `.git` at `$repository`',
    warning: repository == null
        ? null
        : 'warning: there is a `.git` at `$repository`, but git has '
              'nothing to say about this project, so the changed files '
              'are taken from $ledger, which does not see a file that a '
              'shell command wrote. $_seeWhy',
  );
}

const _seeWhy = 'Run `git status` in the project to see why.';

/// The `.git` of the repository the directory [root] looks to be in: the
/// nearest one at or above it, or `null` when there is none. It says
/// that git should know the project, also where git does not answer: it
/// is not installed, it refuses a repository that another user owns, or
/// the repository ignores the directory of the project.
String? _repositoryAbove(String root) {
  var directory = Directory(root).absolute;
  while (true) {
    final candidate = p.join(directory.path, '.git');
    if (FileSystemEntity.typeSync(candidate) != FileSystemEntityType.notFound) {
      return candidate;
    }
    final parent = directory.parent;
    if (parent.path == directory.path) return null;
    directory = parent;
  }
}
