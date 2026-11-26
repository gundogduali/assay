import 'package:assay/assay.dart';
import 'package:assay_cli/src/changes/change_list.dart';
import 'package:assay_cli/src/changes/changed_files_source.dart';
import 'package:assay_cli/src/changes/git.dart';
import 'package:assay_cli/src/changes/git_changed_files.dart';
import 'package:assay_cli/src/changes/git_program.dart';
import 'package:assay_cli/src/changes/listed_changed_files.dart';
import 'package:assay_cli/src/changes/standing_ignores.dart';
import 'package:assay_cli/src/gate/changed_files_origin.dart';
import 'package:assay_cli/src/mark/change_base.dart';
import 'package:assay_cli/src/mark/cross_file_mark.dart';
import 'package:assay_cli/src/mark/mark_file.dart';
import 'package:assay_cli/src/mark/project_mark.dart';
import 'package:assay_cli/src/project/project.dart';
import 'package:assay_cli/src/project_files/shipped_files.dart';
import 'package:assay_cli/src/reporters/console_style.dart';
import 'package:meta/meta.dart';

/// What the change under judgement is the change since, where it is not
/// the commit that is checked out: a mark of the project that `assay mark`
/// wrote, or a commit.
@immutable
sealed class ChangeSince {
  const ChangeSince();

  /// Where the changed files of [project] since this come from, under
  /// [configuration], which says which files are source of the project,
  /// with git run as [git] says.
  ///
  /// Throws a [GitFailure] when git has nothing to say about the project.
  ChangedFilesOrigin originIn(
    Project project, {
    required GitProgram git,
    required Configuration configuration,
  });

  /// The whole-project results that the mark the change is the change
  /// since holds: the result marks them, and the full report lists them.
  CrossFileMark get standing;

  /// The options of `gate` that say this, each word as it was given: what
  /// a person is told to run again repeats them.
  List<String> get options;
}

/// The change since a mark of the project: what differs from the commit
/// that was checked out when the mark was taken, with the Dart files git
/// ignored then as standing ignores, and the shipped files git ignores
/// whose text differs from the mark's. The baseline and the configuration
/// before the change are those of the mark, and the cross-file results it
/// holds stood before the change.
final class SinceMark extends ChangeSince {
  /// The change since [mark], read from the file at [path].
  const SinceMark(this.path, this.mark);

  /// The change since the mark that the file at [path], an absolute path,
  /// holds; [named] is the path as it was given.
  ///
  /// Throws a [MarkFileException] when the file holds no mark, and an
  /// [UnusableChangeSince] when the mark was taken where git had nothing to
  /// say about the project: git cannot say what changed since.
  factory SinceMark.read(String path, {required String named}) {
    final mark = MarkFile(path).read().mark;
    if (mark.base == null) {
      throw UnusableChangeSince(
        'The mark at `$named` was taken where git had nothing to say about '
        'the project, so git cannot say what changed since: a list of the '
        'changed files is needed to judge the change. Give one with '
        '`--changes`.',
      );
    }
    return SinceMark(named, mark);
  }

  /// The path of the mark file, as it was given.
  final String path;

  /// The mark.
  final ProjectMark mark;

  @override
  CrossFileMark get standing => mark.crossFile ?? CrossFileMark.empty;

  @override
  List<String> get options => ['--since', path];

  @override
  ChangedFilesOrigin originIn(
    Project project, {
    required GitProgram git,
    required Configuration configuration,
  }) {
    final base = mark.base ?? const ChangeBase.noCommit();
    final fromGit = GitChangedFiles.of(
      project.root,
      base: base,
      git: git,
      standing: _standingIn(project, configuration),
    );
    if (fromGit == null) {
      throw GitFailure(
        'The changed files cannot be read from git: the mark at `$path` '
        'was taken in a repository, and git has nothing to say about this '
        'project now. Run `git status` in the project to see why.',
      );
    }
    return (
      source: _MarkedChangedFiles(fromGit, mark),
      from: switch (base.commit) {
        final commit? =>
          'from git, compared with the commit '
              '${ConsoleStyle.shortCommit(commit)} of the mark at `$path`',
        null =>
          'from git, in a repository that had no commit when the mark at '
              '`$path` was taken, so every file counts as changed',
      },
      warning: null,
    );
  }

  /// The ignores of [project] that stand since the mark, under
  /// [configuration]: the Dart files git ignored then and the shipped files
  /// it ignored, with what they held, where `secret_in_shipped_file` is on.
  /// `null` where the mark holds no ignored files.
  StandingIgnores? _standingIn(Project project, Configuration configuration) {
    final ignored = mark.ignored;
    if (ignored == null) return null;
    final shipped = mark.ignoredShipped;
    return StandingIgnores(
      ignored,
      isSource: project.sourceUnder(configuration),
      shipped: shipped == null || !ShippedFiles.areJudgedUnder(configuration)
          ? null
          : ShippedIgnores(
              shipped,
              now: () => ShippedFiles.readPathsOf(project),
            ),
    );
  }
}

/// The change since a mark taken where the project was in no repository,
/// as a list of changes names it: git could not say what changed since. The
/// baseline and the configuration before the change are those of the mark,
/// and the cross-file results it holds stood before the change.
///
/// The project can be in a repository now, as where `git init` ran after
/// the mark was taken: git then has no commit to compare with that stands
/// for the mark, and the list stays what says what changed. The run says
/// so in its notes, and warns that the list is what it judges.
final class SinceListedChanges extends ChangeSince {
  /// The change since [mark], read from the file given as [path], that
  /// [list], read from the file given as [listedAt], names; [inRepository]
  /// where the project is in a repository now.
  const SinceListedChanges(
    this.path,
    this.mark,
    this.list, {
    required this.listedAt,
    this.inRepository = false,
  });

  /// The change since the mark in the file given as [mark] that the list
  /// of changes in the file given as [changes] names, each by a path
  /// absolute or relative to the root of [project], with git run as [git].
  ///
  /// Throws an [UnusableChangeSince] when the mark was taken in a
  /// repository: git says what changed since, and no list is taken in its
  /// place. Throws a [MarkFileException] when the file holds no mark, and
  /// a [ChangeListException] when the list cannot be read.
  factory SinceListedChanges.read(
    Project project, {
    required String mark,
    required String changes,
    required GitProgram git,
  }) {
    final marked = MarkFile(project.absolutePath(mark)).read().mark;
    final inRepository = GitChangedFiles.of(project.root, git: git) != null;
    if (marked.base != null) {
      throw UnusableChangeSince(
        inRepository
            ? 'The project is in a git repository, and git says what '
                  'changed: a list of changes is for a mark taken in none. '
                  'Leave out `--changes`.'
            : 'The mark at `$mark` was taken in a git repository, so git '
                  'says what changed since, and a list of changes is not '
                  'taken in its place. Leave out `--changes`.',
      );
    }
    final list = ChangeList.read(
      project.absolutePath(changes),
      named: changes,
      projectRoot: project.root,
    );
    return SinceListedChanges(
      mark,
      marked,
      list,
      listedAt: changes,
      inRepository: inRepository,
    );
  }

  /// The path of the mark file, as it was given.
  final String path;

  /// The mark.
  final ProjectMark mark;

  /// The list of changes.
  final ChangeList list;

  /// The path of the file of the list, as it was given.
  final String listedAt;

  /// Whether the project is in a repository now, although the mark was
  /// taken where it was in none.
  final bool inRepository;

  @override
  CrossFileMark get standing => mark.crossFile ?? CrossFileMark.empty;

  @override
  List<String> get options => ['--since', path, '--changes', listedAt];

  @override
  ChangedFilesOrigin originIn(
    Project project, {
    required GitProgram git,
    required Configuration configuration,
  }) {
    final listed =
        'from the list of changes at `$listedAt`, since the mark '
        'at `$path`';
    final repository = inRepository ? null : repositoryAbove(project.root);
    return (
      source: ListedChangedFiles(project.root, list, mark),
      from: switch ((inRepository, repository)) {
        (true, _) =>
          '$listed, as the project was in no git repository when the mark '
              'was taken, although it is in one now',
        (false, null) => '$listed, as the project is in no git repository',
        (false, final repository?) =>
          '$listed, as git has nothing to say about the project although '
              'there is a `.git` at `$repository`',
      },
      warning: switch ((inRepository, repository)) {
        (true, _) =>
          'warning: the mark at `$path` was taken when the project was in '
              'no git repository, so the changed files are still taken from '
              'the list of changes at `$listedAt`, and git does not check '
              'it. A mark taken now is compared with git.',
        (false, null) => null,
        // Git is not installed, or refuses a repository another user owns.
        (false, final repository?) =>
          'warning: there is a `.git` at `$repository`, but git has nothing '
              'to say about this project, so the changed files are taken '
              'from the list of changes at `$listedAt`, which does not hold '
              'a file that a shell command wrote. Run `git status` in the '
              'project to see why.',
      },
    );
  }
}

/// The change since a commit: what differs from it. Everything before the
/// change is read from git at that commit, and no cross-file result stood
/// before it, as far as the gate knows.
final class SinceCommit extends ChangeSince {
  /// The change since [commit], a commit by its full name, which was given
  /// as [named].
  const SinceCommit(this.commit, {required this.named});

  /// The change since the commit that [named] names in the repository of
  /// the project at [projectRoot], with git run as [git] says.
  ///
  /// Throws an [UnusableChangeSince] when git has nothing to say about the
  /// project, and when it knows no commit by that name.
  factory SinceCommit.resolved(
    String projectRoot,
    String named, {
    required GitProgram git,
  }) {
    if (GitChangedFiles.of(projectRoot, git: git) == null) {
      throw UnusableChangeSince(
        'git has nothing to say about the project, so it cannot say what '
        'changed since `$named`: the project is in no repository, or git '
        'cannot be run.',
      );
    }
    final found = named.isEmpty || named.startsWith('-')
        ? null
        : Git(git, projectRoot).linesIfDone([
            'rev-parse',
            '--verify',
            '--quiet',
            '$named^{commit}',
          ]);
    return switch (found) {
      [final commit] => SinceCommit(commit, named: named),
      _ => throw UnusableChangeSince(
        'git knows no commit `$named` in the repository of the project.',
      ),
    };
  }

  /// The commit, by its full name.
  final String commit;

  /// The commit as it was given.
  final String named;

  @override
  CrossFileMark get standing => .empty;

  @override
  List<String> get options => ['--base', named];

  @override
  ChangedFilesOrigin originIn(
    Project project, {
    required GitProgram git,
    required Configuration configuration,
  }) {
    final fromGit = GitChangedFiles.of(
      project.root,
      base: ChangeBase.commit(commit),
      git: git,
    );
    if (fromGit == null) {
      throw const GitFailure(
        'The changed files cannot be read from git: git has nothing to say '
        'about this project. Run `git status` in the project to see why.',
      );
    }
    final short = ConsoleStyle.shortCommit(commit);
    return (
      source: fromGit,
      from: 'from git, compared with the commit $short given as `$named`',
      warning: null,
    );
  }
}

/// What the change is the change since cannot be used: the mark or the
/// commit does not let git say what changed.
@immutable
final class UnusableChangeSince implements Exception {
  /// Creates the exception that [message] describes.
  const UnusableChangeSince(this.message);

  /// Why, in sentences.
  final String message;

  @override
  String toString() => message;
}

/// The changed files that git gives against the commit of a mark, with the
/// baseline and the options files before the change as the mark holds
/// them.
final class _MarkedChangedFiles implements ChangedFilesSource {
  _MarkedChangedFiles(this._git, this._mark);

  final ChangedFilesSource _git;

  final ProjectMark _mark;

  @override
  List<String> changedFiles() => _git.changedFiles();

  @override
  List<String> deletedFiles() => _git.deletedFiles();

  @override
  List<String> separateRepositoriesWithChanges() =>
      _git.separateRepositoriesWithChanges();

  @override
  BeforeState beforeStateOf(String file) => _git.beforeStateOf(file);

  @override
  Map<String, BeforeState> beforeStatesOf(List<String> files) =>
      _git.beforeStatesOf(files);

  /// The baseline as the mark holds it.
  @override
  BeforeState baselineBefore() => _mark.baseline.before;

  /// The options file as the mark holds it: the mark was taken of every
  /// file the configuration was read from, inside the project or outside.
  @override
  BeforeState optionsFileBefore(Uri address, {required String? file}) =>
      _mark.configuration.before(address);
}
