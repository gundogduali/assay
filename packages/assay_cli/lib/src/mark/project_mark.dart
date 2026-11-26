import 'package:assay_cli/src/baseline/baseline.dart';
import 'package:assay_cli/src/changes/git.dart';
import 'package:assay_cli/src/changes/git_changed_files.dart';
import 'package:assay_cli/src/changes/git_program.dart';
import 'package:assay_cli/src/mark/baseline_mark.dart';
import 'package:assay_cli/src/mark/change_base.dart';
import 'package:assay_cli/src/mark/configuration_mark.dart';
import 'package:assay_cli/src/mark/cross_file_mark.dart';
import 'package:assay_cli/src/mark/ignored_files.dart';
import 'package:assay_cli/src/mark/ignored_shipped_files.dart';
import 'package:assay_cli/src/mark/mark_entries.dart';
import 'package:meta/meta.dart';

/// What a mark of a project is taken with: how its configuration mark is
/// taken, its cross-file mark where it has one, which files are source of
/// the project, how git is run, and who is told of a baseline file that
/// cannot be read.
@immutable
base class MarkMeans {
  /// Creates the means of a mark. Unless given, [git] is the git on the
  /// path, every file counts as source of the project, nobody is told of a
  /// baseline file that cannot be read, and the mark holds no cross-file
  /// mark and no ignored shipped files.
  const MarkMeans({
    required this.configurationMark,
    this.crossFileMark,
    this.isSource,
    this.shippedFiles,
    this.git = const GitProgram(),
    this.onUnreadableBaseline,
  });

  /// Takes the configuration mark of the project, from its options files
  /// as they are now.
  final ConfigurationMark Function() configurationMark;

  /// The cross-file mark, already taken, that the mark holds; `null` where
  /// it holds none.
  final CrossFileMark? crossFileMark;

  /// Gives what says of a file, by its path relative to the project root
  /// with forward slashes, whether it is source of the project under the
  /// configuration as it is now: one that assay's engine judges where it
  /// is a Dart file. Only such a file is kept among the ignored files, so
  /// that they stay few. It is asked only in a repository. Without it
  /// every file counts as source.
  final bool Function(String file) Function()? isSource;

  /// Gives the files the app ships whose text the check of the shipped
  /// files reads, each by its path relative to the project root with
  /// forward slashes: those that git ignores are kept with a digest of
  /// what they hold. It is asked only in a repository. Without it the mark
  /// holds no ignored shipped files.
  final List<String> Function()? shippedFiles;

  /// How git is run.
  final GitProgram git;

  /// Is told why, when the baseline file cannot be read. That does not
  /// keep the mark from being taken: its baseline mark then says that the
  /// baseline is not known.
  final void Function(BaselineException failure)? onUnreadableBaseline;
}

/// A mark of a project: the state of the project at one moment, as far as
/// a later judgement of what changed since needs it. It is what `assay
/// mark` writes to a file.
///
/// It holds the commit that was checked out, the Dart files and the
/// shipped files git ignored, all three only in a repository, the
/// baseline mark, the configuration mark, and the cross-file mark where
/// one was taken.
@immutable
final class ProjectMark {
  /// Creates the mark of the parts given.
  const ProjectMark({
    required this.baseline,
    required this.configuration,
    this.base,
    this.ignored,
    this.ignoredShipped,
    this.crossFile,
  });

  /// Takes the mark of the project at the directory [projectRoot] now,
  /// with [means].
  ///
  /// A project outside a repository, or one git cannot be run for, has no
  /// [base], no [ignored] files and no [ignoredShipped] ones.
  ///
  /// Throws a [GitFailure] when git knows the project and does not say
  /// which files it ignores.
  factory ProjectMark.taken(String projectRoot, MarkMeans means) {
    final git = GitChangedFiles.of(projectRoot, git: means.git);
    final shipped = means.shippedFiles;
    return ProjectMark(
      base: git?.base,
      ignored: git == null
          ? null
          : IgnoredFiles(
              git.ignoredDartFiles(isSource: means.isSource?.call()),
            ),
      ignoredShipped: git == null || shipped == null
          ? null
          : IgnoredShippedFiles.among(shipped(), Git(means.git, projectRoot)),
      baseline: BaselineMark.taken(
        projectRoot,
        onUnreadable: means.onUnreadableBaseline,
      ),
      configuration: means.configurationMark(),
      crossFile: means.crossFileMark,
    );
  }

  /// The mark that [entries] keep, or `null` where they keep no baseline
  /// mark or no configuration mark: they hold no mark.
  ///
  /// Throws what [MarkEntries.notA] gives when an entry is not the part it
  /// is named for.
  static ProjectMark? of(MarkEntries<Object?> entries) {
    final baseline = BaselineMark.of(entries);
    final configuration = ConfigurationMark.of(entries);
    if (baseline == null || configuration == null) return null;
    return ProjectMark(
      base: ChangeBase.of(entries),
      ignored: IgnoredFiles.of(entries),
      ignoredShipped: IgnoredShippedFiles.of(entries),
      baseline: baseline,
      configuration: configuration,
      crossFile: entries[CrossFileMark.entry] == null
          ? null
          : CrossFileMark.of(entries),
    );
  }

  /// The commit that was checked out, or `null` outside a repository.
  final ChangeBase? base;

  /// The Dart files git ignored, or `null` outside a repository.
  final IgnoredFiles? ignored;

  /// The shipped files git ignored, with what they held, or `null` outside
  /// a repository, in a mark that an earlier release took and in one taken
  /// where `secret_in_shipped_file` was off.
  final IgnoredShippedFiles? ignoredShipped;

  /// What the baseline was.
  final BaselineMark baseline;

  /// What the options files held.
  final ConfigurationMark configuration;

  /// The whole-project results that stood, of the cross-file and the
  /// project-file checks, or `null` where none were looked for.
  final CrossFileMark? crossFile;

  /// [entries] with every part of this mark added.
  Holder storedIn<Holder extends MarkEntries<Holder>>(Holder entries) {
    final marked = configuration.storedIn(baseline.storedIn(entries));
    final based = base?.storedIn(marked) ?? marked;
    final listed = ignored?.storedIn(based) ?? based;
    final shipped = ignoredShipped?.storedIn(listed) ?? listed;
    return crossFile?.storedIn(shipped) ?? shipped;
  }

  @override
  String toString() => 'ProjectMark($base, $baseline, $configuration)';
}
