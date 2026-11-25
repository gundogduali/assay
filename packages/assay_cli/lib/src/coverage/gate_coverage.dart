import 'package:assay_cli/src/changes/new_lines.dart';
import 'package:assay_cli/src/coverage/file_coverage.dart';
import 'package:assay_cli/src/coverage/project_coverage.dart';
import 'package:meta/meta.dart';

/// The line coverage a judgement of the gate was given a coverage report
/// for: of the project and, on a change, of the new lines of each changed
/// file that is measured.
@immutable
final class GateCoverage {
  /// Creates the coverage of [project] by its report, and on a change of
  /// the new lines [newLines] of each changed file measured, by the file's
  /// path relative to the project root. A file of [newLines] that
  /// [project] does not measure is left out.
  GateCoverage(this.project, {Map<String, NewLines>? newLines})
    : _newLines = newLines == null
          ? null
          : Map.unmodifiable({
              for (final file in project.files) file.path: ?newLines[file.path],
            });

  /// The coverage of the project by the report.
  final ProjectCoverage project;

  /// The new lines of each changed file measured, or `null` in the project
  /// judgement, which judges no change.
  final Map<String, NewLines>? _newLines;

  /// Whether the coverage is that of a change, which has new lines.
  bool get isOfAChange => _newLines != null;

  /// The new coverable lines of each changed file measured and how many of
  /// them ran, by the file's path, in the order of the paths; `null` in the
  /// project judgement.
  Map<String, CoverageCount>? get newLinesByFile => switch (_newLines) {
    null => null,
    final newLines => {
      for (final file in project.files)
        if (newLines[file.path] case final lines?)
          file.path: _newIn(file, lines),
    },
  };

  /// The new coverable lines of the change and how many of them ran;
  /// `null` in the project judgement.
  CoverageCount? get newLines => switch (newLinesByFile) {
    null => null,
    final byFile => CoverageCount.sum(byFile.values),
  };

  /// The files measured that are stale, by their paths: what the report
  /// says of them is not what they hold now.
  List<String> get staleFiles => [
    for (final file in project.files)
      if (file.stale) file.path,
  ];

  /// The changed files measured that are stale and hold a new line, by
  /// their paths: the new coverable lines of such a file cannot be told
  /// from the report. None in the project judgement.
  List<String> get staleChangedFiles => [
    for (final file in project.files)
      if (file.stale && _holdsANewLine(_newLines?[file.path])) file.path,
  ];

  static bool _holdsANewLine(NewLines? lines) => switch (lines) {
    null => false,
    AllLinesNew() => true,
    SomeLinesNew(:final lines) => lines.isNotEmpty,
  };

  /// The coverable lines of [file] that [lines] holds, and how many of them
  /// ran.
  static CoverageCount _newIn(FileCoverage file, NewLines lines) =>
      CoverageCount(
        coverable: file.coverable.where(lines.contains).length,
        covered: file.covered.where(lines.contains).length,
      );
}
