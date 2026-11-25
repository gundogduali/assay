import 'package:assay_cli/src/changes/new_lines.dart';
import 'package:assay_cli/src/gate/change_under_judgement.dart';
import 'package:assay_cli/src/project/project.dart';

/// The new lines of a change under judgement.
extension NewLinesOfChange on ChangeUnderJudgement {
  /// The new lines of each changed file the gate judges in [project] that
  /// [where] keeps, by the file's path relative to the project root: its
  /// text now against its before-state, see [newLinesOf]. A changed file
  /// that could not be judged has none, and neither has a file the gate
  /// does not judge.
  ///
  /// The before-state of every file kept is read: through git, that is two
  /// runs of git for each.
  ///
  /// Throws a `GitFailure` when git does not say what a file held.
  Map<String, NewLines> newLinesIn(
    Project project, {
    required bool Function(String file) where,
  }) => {
    for (final file in judged)
      if (where(file))
        file: newLinesOf(
          before: beforeStateOf(file),
          now: project.textOf(project.absolutePath(file)),
        ),
  };
}
