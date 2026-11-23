import 'package:assay_cli/src/result/checks_run.dart';
import 'package:meta/meta.dart';

/// What became of one check in a run of the cross-file checks or of the
/// asset checks.
enum CrossFileCheckStatus {
  /// The check ran, and its results are among the violations.
  ran('ran'),

  /// The configuration switches the check off, so it did not run.
  off('off'),

  /// The check threw while it ran. It has no result, and the other checks
  /// ran all the same.
  failed('failed');

  const CrossFileCheckStatus(this.key);

  /// The name of the status in the result schema.
  final String key;
}

/// One check of a run of the cross-file checks or of the asset checks, by
/// its name, with what became of it.
@immutable
final class CrossFileCheckOutcome {
  /// Creates the outcome of the check named [name].
  const CrossFileCheckOutcome(this.name, this.status, {this.failure});

  /// The name of the check, as the configuration names it.
  final String name;

  /// What became of the check.
  final CrossFileCheckStatus status;

  /// For a check that failed, what it threw and that it is a defect of the
  /// check; `null` for any other.
  final String? failure;
}

/// What a run of the cross-file checks says of itself, beside its results:
/// which checks it ran, and how long it took. Only the result of
/// `cross-file` holds one.
@immutable
final class CrossFileReport implements ChecksRun {
  /// Creates the report of a run that read [filesRead] files and took
  /// [took].
  ///
  /// [notChecked] are the files beside the files of the result in which the
  /// checks could not judge.
  CrossFileReport({
    required Iterable<CrossFileCheckOutcome> checks,
    required this.filesRead,
    required this.took,
    Iterable<String> notChecked = const [],
  }) : checks = List.unmodifiable(checks),
       notChecked = Set.unmodifiable(notChecked);

  @override
  final List<CrossFileCheckOutcome> checks;

  /// How many Dart files the pass read: every Dart file of the project,
  /// those in excluded paths among them.
  final int filesRead;

  /// How long the pass and the checks took together.
  @override
  final Duration took;

  /// The files that are not among the files of the result and in which
  /// the checks could not judge, each by its path relative to the project
  /// root, with forward slashes: a Dart file in an excluded path that does
  /// not compile, in which `unused_l10n` may place its results all the
  /// same, and the translation files of a directory that holds one that
  /// cannot be read. A run speaks for no result in them that it does not
  /// find. The result schema does not carry them.
  final Set<String> notChecked;

  @override
  List<String> namesWith(CrossFileCheckStatus status) => [
    for (final check in checks)
      if (check.status == status) check.name,
  ];
}
