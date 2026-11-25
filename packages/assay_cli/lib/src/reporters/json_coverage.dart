import 'package:assay_cli/src/coverage/file_coverage.dart';
import 'package:assay_cli/src/coverage/project_coverage.dart';

/// [coverage] as the result schema holds a line coverage (`$defs/coverage`):
/// the report by the path it was given by, each file measured with its
/// coverable, covered and ignored lines, the total with its share, and the
/// counts of the files measured that the report does not list and of the
/// files it lists that are not measured.
///
/// A count is a number of lines; the share in percent, rounded to one
/// decimal, is for showing, and `null` where no line is coverable.
Map<String, Object?> coverageJson(ProjectCoverage coverage) => {
  'report': coverage.report,
  'files': [for (final file in coverage.files) _file(file)],
  'total': _count(coverage.total),
  'notInReport': coverage.notInReport,
  'leftOut': coverage.leftOut,
  'outsideProject': coverage.outsideProject,
};

Map<String, Object?> _file(FileCoverage file) => {
  'path': file.path,
  'coverableLines': file.coverable.length,
  'coveredLines': file.covered.length,
  'ignoredLines': file.ignored.length,
  'inReport': file.inReport,
  'stale': file.stale,
};

Map<String, Object?> _count(CoverageCount count) => {
  'coverableLines': count.coverable,
  'coveredLines': count.covered,
  'percent': count.percent,
};
