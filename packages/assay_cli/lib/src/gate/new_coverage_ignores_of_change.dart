import 'package:assay_cli/src/coverage/coverage_ignores.dart';
import 'package:assay_cli/src/coverage/new_coverage_ignores.dart';
import 'package:assay_cli/src/gate/change_under_judgement.dart';
import 'package:assay_cli/src/project/project.dart';
import 'package:assay_cli/src/result/gate_details.dart';

/// The new coverage-ignore comments of a change under judgement.
extension NewCoverageIgnoresOfChange on ChangeUnderJudgement {
  /// The new coverage-ignore comments of the change in [project]: the
  /// comments in the changed files the gate judges that the before-state of
  /// their file does not hold, and those in the changed files it could not
  /// judge, see [newCoverageIgnoresOf]. They are found in every such file,
  /// under `lib/` or not.
  ///
  /// They are read from the text of each file, so also from one that does
  /// not compile. The before-state is asked only for a file that holds such
  /// a comment now: no other file can hold a new one, and a change without
  /// one asks git for nothing more.
  ///
  /// Throws a `GitFailure` when git does not say what a file held.
  List<NewCoverageIgnore> newCoverageIgnoresIn(Project project) => [
    for (final file in [...judged, ...couldNotBeJudged])
      if (project.textOf(project.absolutePath(file)) case final now
          when coverageIgnoresOf(now).isNotEmpty)
        ...newCoverageIgnoresOf(
          file: file,
          now: now,
          before: beforeStateOf(file),
        ),
  ];
}
