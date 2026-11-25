import 'package:assay_cli/src/coverage/file_coverage.dart';
import 'package:assay_cli/src/coverage/project_coverage.dart';

/// [coverage] as the result schema holds a line coverage (`$defs/coverage`):
/// the report by the path it was given by, each file measured with its
/// coverable, covered and ignored lines, the total with its share, and the
/// counts of the files measured that the report does not list, of the
/// files it lists that are not measured and of those it lists that are no
/// longer there.
///
/// With [newLines], the new coverable lines of each changed file measured
/// and how many of them ran, by the file's path, as the gate on a change
/// counts them: each of those files holds its new counts as well, and the
/// sum of them stands after the total.
///
/// A count is a number of lines; the share in percent, rounded down to one
/// decimal, is for showing, and `null` where no line is coverable.
Map<String, Object?> coverageJson(
  ProjectCoverage coverage, {
  Map<String, CoverageCount>? newLines,
}) => {
  'report': coverage.report,
  'files': [
    for (final file in coverage.files) _file(file, newLines?[file.path]),
  ],
  'total': _count(coverage.total),
  if (newLines != null) 'newLines': _count(CoverageCount.sum(newLines.values)),
  'notInReport': coverage.notInReport,
  'leftOut': coverage.leftOut,
  'outsideProject': coverage.outsideProject,
  'gone': coverage.gone.length,
};

Map<String, Object?> _file(FileCoverage file, CoverageCount? newLines) => {
  'path': file.path,
  'coverableLines': file.coverable.length,
  'coveredLines': file.covered.length,
  'ignoredLines': file.ignored.length,
  'inReport': file.inReport,
  'stale': file.stale,
  if (newLines != null) ...{
    'newCoverableLines': newLines.coverable,
    'newCoveredLines': newLines.covered,
  },
};

Map<String, Object?> _count(CoverageCount count) => {
  'coverableLines': count.coverable,
  'coveredLines': count.covered,
  'percent': count.percent,
};
