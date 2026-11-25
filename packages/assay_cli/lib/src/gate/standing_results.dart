import 'package:assay/assay.dart';
import 'package:assay_cli/src/changes/new_lines.dart';
import 'package:assay_cli/src/gate/change_under_judgement.dart';
import 'package:assay_cli/src/gate/new_lines_of_change.dart';
import 'package:assay_cli/src/gate/whole_project_pass.dart';
import 'package:assay_cli/src/mark/cross_file_mark.dart';
import 'package:assay_cli/src/project/project.dart';
import 'package:assay_cli/src/result/result.dart';
import 'package:assay_cli/src/result/result_violation.dart';

/// The results of the cross-file checks that stood at the start of a
/// change under judgement.
extension StandingResultsOfChange on ChangeUnderJudgement {
  /// The results of the cross-file checks that stood at the start of this
  /// change in [project], of those that [pass], the cross-file pass of its
  /// run, found: those of [marked], the mark the change is the change
  /// since, by their fingerprints, but for the regions of
  /// `duplicated_code`, each of which stood unless it holds a new code line
  /// of the change.
  ///
  /// A region of duplicated code is made by the change only where one of
  /// its code lines, the lines a token of its code lies on, is a new line
  /// of its file (see [newLinesIn]): a copy the change made, in a new file
  /// or in one that was there, and code the change wrote into a copy. Every
  /// other region stood, also where the change moved its first line, and
  /// so its fingerprint: where it split a copy, where a copy it made of a
  /// whole file widens the region of that file to what the two share, and
  /// where a copy it put above the region in its file takes the region's
  /// place among those whose first lines read alike. So a session is
  /// handed only the duplication it made, and never a region of a file it
  /// did not touch. A region the change made is never in the mark, though
  /// its fingerprint may be.
  ///
  /// The before-state is read only of the changed files that hold a
  /// region, of all of them at once, and once for whatever else needs it.
  ///
  /// Throws a `GitFailure` when git does not say what a file held.
  CrossFileMark standingIn(
    Project project, {
    required CrossFileMark marked,
    required WholeProjectRun? pass,
  }) {
    final found = pass?.result;
    final regions = [
      for (final violation in found?.violations ?? const <ResultViolation>[])
        if (violation.rule == CrossFileCheck.duplicatedCode.key) violation,
    ];
    if (found == null || regions.isEmpty) return marked;
    final made = _madeIn(project, regions, found);
    return CrossFileMark([
      for (final fingerprint in marked.fingerprints)
        if (!made.contains(fingerprint)) fingerprint,
      for (final region in regions)
        if (!made.contains(region.fingerprint.published))
          region.fingerprint.published,
    ]);
  }

  /// The published fingerprints of the [regions] of duplicated code, of
  /// [found], the result of the cross-file pass in [project], that hold a
  /// new code line of this change.
  Set<String> _madeIn(
    Project project,
    List<ResultViolation> regions,
    AssayResult found,
  ) {
    final holding = {for (final region in regions) region.file};
    final newLines = newLinesIn(project, where: holding.contains);
    final duplication = found.crossFile?.duplication;
    return {
      for (final region in regions)
        if (newLines[region.file] case final lines?
            when _holdsNew(
              region.range,
              lines,
              codeLines: duplication
                  ?.files[project.absolutePath(region.file)]
                  ?.codeLineNumbers,
            ))
          region.fingerprint.published,
    };
  }

  /// Whether a code line of [range], of a file whose new lines are
  /// [lines], is new. The code lines of the file are [codeLines], and
  /// every line of the range is taken for one where they are not known.
  static bool _holdsNew(
    ViolationRange range,
    NewLines lines, {
    required List<int>? codeLines,
  }) {
    final first = range.startLine;
    final last = range.endLine;
    final candidates =
        codeLines ??
        Iterable<int>.generate(last - first + 1, (index) => first + index);
    return candidates.any(
      (line) => line >= first && line <= last && lines.contains(line),
    );
  }
}
