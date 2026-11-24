import 'dart:io';

import 'package:assay_cli/src/changes/changed_files_source.dart';
import 'package:assay_cli/src/changes/git_changed_files.dart';
import 'package:assay_cli/src/changes/git_program.dart';
import 'package:assay_cli/src/gate/gate_run.dart';
import 'package:assay_cli/src/project/project.dart';
import 'package:assay_cli/src/reporters/console_style.dart';
import 'package:path/path.dart' as p;

/// Where the changed files of a change under judgement come from, in
/// words as well, the middle of a sentence, and what to warn of when it is
/// not where they should.
typedef ChangedFilesOrigin = ({
  ChangedFilesSource source,
  String from,
  String? warning,
});

/// Where the changed files of [project] come from where nothing says what
/// the change is the change since: from git, what differs from the commit
/// that is checked out. [git] is how git is run.
///
/// Throws a [NoChangeToJudge] when the project is in no repository, and a
/// [GitFailure] when git has nothing to say about a project that looks to
/// be in one.
ChangedFilesOrigin changedFilesOriginOf(
  Project project, {
  required GitProgram git,
}) {
  final fromGit = GitChangedFiles.of(project.root, git: git);
  if (fromGit != null) {
    return (
      source: fromGit,
      from: switch (fromGit.base.commit) {
        final commit? =>
          'from git, compared with the commit that is checked out, '
              '${ConsoleStyle.shortCommit(commit)}',
        null =>
          'from git, in a repository with no commit, so every file counts '
              'as changed',
      },
      warning: null,
    );
  }
  throw _nothingSaysWhatChanged(_repositoryAbove(project.root));
}

/// What is thrown where git has nothing to say about the project and
/// nothing says what the change is the change since: [repository] is the
/// `.git` the project looks to be in, or `null`.
Exception _nothingSaysWhatChanged(String? repository) {
  if (repository == null) {
    return const NoChangeToJudge(
      'the project is in no git repository, so git cannot say what changed',
    );
  }
  // Git would say what changed, and does not. Nothing else can.
  return GitFailure(
    'The changed files cannot be read from git: there is a `.git` at '
    '`$repository`, but git has nothing to say about this project. '
    'Run `git status` in the project to see why.',
  );
}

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
