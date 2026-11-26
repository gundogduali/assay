import 'package:assay_cli/src/result/checks_run.dart';
import 'package:assay_cli/src/result/cross_file_report.dart';
import 'package:meta/meta.dart';

/// What a run of the project-file checks says of itself, beside its
/// results: which checks it ran, how many files they read, which of them
/// they could not check and how long the run took. Only the result of
/// `project-files` holds one.
@immutable
final class ProjectFileReport implements ChecksRun {
  /// Creates the report of a run whose checks read [filesRead] files and
  /// that took [took].
  ///
  /// [notChecked] are the files that were read and that the checks could
  /// not judge, such as a file that is not of the format it should be, and
  /// [whyNotChecked] says why, one sentence for each. [setAside] are the
  /// files that a check left unread on a change, which did not touch them.
  /// [judgedNoFile] are the checks that ran and could not tell which files
  /// they judge.
  ProjectFileReport({
    required Iterable<CrossFileCheckOutcome> checks,
    required this.filesRead,
    required this.took,
    Iterable<String> notChecked = const [],
    Iterable<String> whyNotChecked = const [],
    Iterable<String> setAside = const [],
    Iterable<String> judgedNoFile = const [],
  }) : checks = List.unmodifiable(checks),
       notChecked = Set.unmodifiable(notChecked),
       whyNotChecked = List.unmodifiable(whyNotChecked),
       setAside = Set.unmodifiable(setAside),
       judgedNoFile = Set.unmodifiable(judgedNoFile);

  @override
  final List<CrossFileCheckOutcome> checks;

  /// How many files the checks read: none when no check that ran read one.
  final int filesRead;

  /// How long the reading and the checks took together.
  @override
  final Duration took;

  /// The files that the checks read and could not judge, each by its path
  /// relative to the project root, with forward slashes. They are not
  /// among the files of the result. The result schema does not carry
  /// them.
  final Set<String> notChecked;

  @override
  final List<String> whyNotChecked;

  /// The files that a check set aside on a change, which did not touch
  /// them, each by its path relative to the project root, with forward
  /// slashes: a shipped file that `secret_in_shipped_file` did not read,
  /// whose results stood before the change. No result is in them, and the
  /// baseline keeps the entries of their results. None in a run on the
  /// project as it is, as every run of `project-files` is.
  final Set<String> setAside;

  /// The names of the checks that ran and could not tell which files they
  /// judge, so that they judged none: `secret_in_shipped_file` where the
  /// pubspec says nothing of what ships, as where it is not valid YAML.
  /// They are among the checks that ran, and the baseline keeps every entry
  /// of theirs, in whatever file. The result schema does not carry them.
  final Set<String> judgedNoFile;

  @override
  List<String> namesWith(CrossFileCheckStatus status) => [
    for (final check in checks)
      if (check.status == status) check.name,
  ];
}
