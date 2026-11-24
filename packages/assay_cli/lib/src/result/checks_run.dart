import 'package:assay_cli/src/result/cross_file_report.dart';

/// What a run of whole-project checks says of itself beside its results:
/// the run of the cross-file checks, or of the asset checks.
abstract interface class ChecksRun {
  /// The checks the run was asked for, in the order of the checks.
  List<CrossFileCheckOutcome> get checks;

  /// How long the run took.
  Duration get took;

  /// Why the checks that ran judged nothing in some part of the project,
  /// one sentence for each such part; none where they judged everywhere.
  List<String> get whyNotChecked;

  /// The names of the checks with [status].
  List<String> namesWith(CrossFileCheckStatus status);
}
