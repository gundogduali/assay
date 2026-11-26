import 'package:assay/assay.dart';
import 'package:assay_cli/src/changes/changed_files_source.dart';
import 'package:assay_cli/src/changes/new_lines.dart';
import 'package:assay_cli/src/gate/change_under_judgement.dart';
import 'package:assay_cli/src/gate/new_lines_of_change.dart';
import 'package:assay_cli/src/gate/whole_project_pass.dart';
import 'package:assay_cli/src/mark/cross_file_mark.dart';
import 'package:assay_cli/src/project/project.dart';
import 'package:assay_cli/src/project_files/platform_files.dart';
import 'package:assay_cli/src/project_files/shipped_files.dart';
import 'package:assay_cli/src/result/result.dart';
import 'package:assay_cli/src/result/result_violation.dart';

/// The whole-project results that stood at the start of a change under
/// judgement.
extension StandingResultsOfChange on ChangeUnderJudgement {
  /// The whole-project results that stood at the start of this change in
  /// [project], of those that [pass], the whole-project run of its
  /// judgement, found: those of [marked], the mark the change is the
  /// change since, by their fingerprints; the regions of `duplicated_code`,
  /// each of which stood unless it holds a new code line of the change;
  /// and the results of the project-file checks, each of which stood
  /// unless the change made it.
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
  /// A result of a project-file check is made by the change only where it
  /// is not in [marked] and the change touched its file: wrote it, or
  /// created it; and a result of a whole file, such as a key store shipped
  /// as an asset, only where the change created its file. A result of
  /// `secret_in_shipped_file` is also made where the change touched the
  /// pubspec, which says what ships, and [marked] does not hold it: a
  /// newly declared directory ships the files it holds. So is a result of
  /// `cleartext_traffic_allowed` in the network security configuration
  /// that a manifest names, where the change touched a manifest of the
  /// release build, which says which configuration the app takes, and
  /// [marked] does not hold it: a configuration that the change named
  /// permits what it permits. Every other result stood, also on a change
  /// since a mark that holds none, such as one taken without the
  /// whole-project checks or by an earlier release, and on a change since
  /// a commit: so a session is never handed a result in a file it did not
  /// touch, but where it touched the file that says which files are
  /// judged, nor one of a file it only edited that the mark holds.
  ///
  /// The before-state is read only of the changed files that hold a
  /// region, and of those that hold the result of a whole file, of all of
  /// them at once, and once for whatever else needs it.
  ///
  /// Throws a `GitFailure` when git does not say what a file held.
  CrossFileMark standingIn(
    Project project, {
    required CrossFileMark marked,
    required WholeProjectRun? pass,
  }) {
    final found = pass?.crossFile?.result;
    final regions = _regionsIn(found);
    final ofProjectFiles = [...?pass?.projectFiles?.result?.violations];
    if (regions.isEmpty && ofProjectFiles.isEmpty) return marked;
    final made = {
      if (found != null && regions.isNotEmpty)
        ..._madeIn(project, regions, found),
      ..._projectFileResultsMade(ofProjectFiles, marked),
    };
    return CrossFileMark([
      for (final fingerprint in marked.fingerprints)
        if (!made.contains(fingerprint)) fingerprint,
      for (final result in [...regions, ...ofProjectFiles])
        if (!made.contains(result.fingerprint.published))
          result.fingerprint.published,
    ]);
  }

  /// The results of `duplicated_code` among those of [found], the result
  /// of the cross-file checks, where they ran.
  static List<ResultViolation> _regionsIn(AssayResult? found) => [
    for (final violation in found?.violations ?? const <ResultViolation>[])
      if (violation.rule == CrossFileCheck.duplicatedCode.key) violation,
  ];

  /// The published fingerprints of the [results] of the project-file
  /// checks that this change made, which [marked] does not hold: each in a
  /// file the change touched, and a result of a whole file in one it
  /// created; on a change that touched the pubspec, each result of the
  /// check of the shipped files; and on a change that touched a manifest
  /// of the release build, each result in the network security
  /// configuration it names.
  Set<String> _projectFileResultsMade(
    List<ResultViolation> results,
    CrossFileMark marked,
  ) {
    final shipping = touches(ShippedFiles.pubspec);
    final naming = PlatformFiles.releaseManifests.any(touches);
    bool listedAnew(ResultViolation result) =>
        (shipping && _isShipped(result)) ||
        (naming && _isOfConfiguration(result));
    final unmarked = [
      for (final result in results)
        if (!marked.contains(result.fingerprint)) result,
    ];
    return {
      ..._madeInTouchedFiles([
        for (final result in unmarked)
          if (!listedAnew(result)) result,
      ]),
      for (final result in unmarked)
        if (listedAnew(result)) result.fingerprint.published,
    };
  }

  /// The published fingerprints of the [results] of the project-file
  /// checks that this change made by touching their files: each in a file
  /// it touched, and a result of a whole file in one it created.
  Set<String> _madeInTouchedFiles(List<ResultViolation> results) {
    final touched = [
      for (final result in results)
        if (touches(result.file)) result,
    ];
    final before = beforeStatesOf([
      for (final result in touched)
        if (result.isOfWholeFile) result.file,
    ]);
    return {
      for (final result in touched)
        if (!result.isOfWholeFile || before[result.file] is NoBeforeState)
          result.fingerprint.published,
    };
  }

  /// Whether [result] is one of the check of the shipped files.
  static bool _isShipped(ResultViolation result) =>
      result.rule == ProjectFileCheck.secretInShippedFile.key;

  /// Whether [result] is one of `cleartext_traffic_allowed` in a network
  /// security configuration: in a file of the check that is no manifest
  /// and no `Info.plist`.
  static bool _isOfConfiguration(ResultViolation result) =>
      result.rule == ProjectFileCheck.cleartextTrafficAllowed.key &&
      !PlatformFiles.releaseManifests.contains(result.file) &&
      !PlatformFiles.infoPlists.contains(result.file);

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
