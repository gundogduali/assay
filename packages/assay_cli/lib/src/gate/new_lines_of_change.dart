import 'package:assay_cli/src/changes/changed_files_source.dart';
import 'package:assay_cli/src/changes/new_lines.dart';
import 'package:assay_cli/src/coverage/gate_coverage.dart';
import 'package:assay_cli/src/coverage/project_coverage.dart';
import 'package:assay_cli/src/duplication/gate_duplication.dart';
import 'package:assay_cli/src/duplication/reported_duplication.dart';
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
  /// The before-state of every file kept is read, of all of them at once:
  /// through git, that is two runs of git for every hundred files.
  ///
  /// Throws a `GitFailure` when git does not say what a file held.
  Map<String, NewLines> newLinesIn(
    Project project, {
    required bool Function(String file) where,
  }) {
    final kept = [
      for (final file in judged)
        if (where(file)) file,
    ];
    final before = beforeStatesOf(kept);
    return {
      for (final file in kept)
        file: newLinesOf(
          before: before[file] ?? const NoBeforeState(),
          now: project.textOf(project.absolutePath(file)),
        ),
    };
  }

  /// The line coverage of the change in [project] by [coverage], the
  /// coverage of the project: with the new lines of each changed file that
  /// [coverage] measures, see [newLinesIn]. The before-state is read of
  /// those files alone.
  ///
  /// Throws a `GitFailure` when git does not say what a file held.
  GateCoverage coverageIn(Project project, ProjectCoverage coverage) {
    final measured = {for (final file in coverage.files) file.path};
    return GateCoverage(
      coverage,
      newLines: newLinesIn(project, where: measured.contains),
    );
  }

  /// The duplicated code of the change in [project] by [duplication], that
  /// of the files the check `duplicated_code` read: with the new lines of
  /// each changed file among them, see [newLinesIn]. The before-state is
  /// read of those files alone, and once for the coverage and the
  /// duplication together.
  ///
  /// Throws a `GitFailure` when git does not say what a file held.
  GateDuplication duplicationIn(
    Project project,
    ReportedDuplication duplication,
  ) => GateDuplication(
    duplication,
    newLines: newLinesIn(project, where: duplication.files.containsKey),
  );
}
