import 'package:assay_cli/src/changes/git.dart';
import 'package:assay_cli/src/changes/git_program.dart';
import 'package:assay_cli/src/metrics/metric_collection.dart';
import 'package:assay_cli/src/project/project.dart';
import 'package:assay_cli/src/version.dart';
import 'package:meta/meta.dart';

/// The commit a snapshot was taken at: the one that was checked out.
@immutable
final class SnapshotCommit {
  /// Creates the record of the commit [id], made at [committedAt], with
  /// [branch] checked out.
  const SnapshotCommit({
    required this.id,
    required this.committedAt,
    this.branch,
  });

  /// The commit that is checked out, as git names it in the directory
  /// [git] runs in, or `null` where there is none: the directory is in no
  /// repository, the repository holds no commit yet, git cannot be run or
  /// does not say when the commit was made. Git is asked three questions,
  /// and none of the answers is an error.
  static SnapshotCommit? of(Git git) {
    final checkedOut = git.linesIfDone([
      'rev-parse',
      '--verify',
      '--quiet',
      'HEAD^{commit}',
    ]);
    if (checkedOut case [final id]) {
      final made = git.linesIfDone([
        'show',
        '-s',
        '--no-show-signature',
        '--format=%cI',
        id,
      ]);
      final committedAt = DateTime.tryParse(made?.firstOrNull ?? '');
      if (committedAt == null) return null;
      final branch = git.linesIfDone(['symbolic-ref', '--short', '-q', 'HEAD']);
      return SnapshotCommit(
        id: id,
        committedAt: toTheSecond(committedAt),
        branch: branch?.firstOrNull,
      );
    }
    return null;
  }

  /// The name of the commit, in full.
  final String id;

  /// When the commit was made: its committer date, in UTC to the second.
  final DateTime committedAt;

  /// The name of the branch that was checked out, such as `main`, or
  /// `null` where no branch was, as in a checkout of the commit alone.
  final String? branch;
}

/// The versions of assay a snapshot was taken with.
@immutable
final class SnapshotVersions {
  /// Creates the record of the versions [assay] and [assayLints].
  const SnapshotVersions({required this.assay, this.assayLints});

  /// The version of assay's command-line program.
  final String assay;

  /// The version of the `assay_lints` package the project resolves, the one
  /// its preset comes from, or `null` where it resolves none.
  final String? assayLints;
}

/// When and where a run that a snapshot records was: the moment, the commit
/// that was checked out, the versions of assay and the package.
@immutable
final class SnapshotPlace {
  /// Creates the record of a run at [at], at [commit], with [versions], of
  /// [package].
  const SnapshotPlace({
    required this.at,
    required this.versions,
    this.commit,
    this.package,
  });

  /// The place of a run in [project] at [now], with git run as [git] in
  /// the project root: read once, after the run, by the command that
  /// writes the snapshot. Without [git] it is at no commit, and git is not
  /// asked: a run compared with a snapshot is told apart from it by the
  /// point compared with, not by its own commit.
  factory SnapshotPlace.of(
    Project project, {
    required DateTime now,
    GitProgram? git,
  }) => SnapshotPlace(
    at: toTheSecond(now),
    commit: git == null ? null : SnapshotCommit.of(Git(git, project.root)),
    versions: SnapshotVersions(
      assay: assayVersion,
      assayLints: project.resolvedAssayLintsVersion,
    ),
    package: MetricCollection.packageOf(project),
  );

  /// The moment of the run, by the program's clock, in UTC to the second.
  final DateTime at;

  /// The commit that was checked out, or `null` where there was none.
  final SnapshotCommit? commit;

  /// The versions of assay.
  final SnapshotVersions versions;

  /// The name of the package, as its pubspec states it, or `null` where
  /// the pubspec states none.
  final String? package;
}

/// [moment] in UTC, without the parts of a second.
DateTime toTheSecond(DateTime moment) {
  final utc = moment.toUtc();
  return DateTime.utc(
    utc.year,
    utc.month,
    utc.day,
    utc.hour,
    utc.minute,
    utc.second,
  );
}
