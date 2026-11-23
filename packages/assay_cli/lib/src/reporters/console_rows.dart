/// How the console reporter sets the rows of a file: the order of the
/// violations, and the place each row starts with.
library;

import 'package:assay/assay.dart';
import 'package:assay_cli/src/result/result_violation.dart';

/// The violations of each file, the files in the order of their paths and
/// the violations of a file in source order.
Map<String, List<ResultViolation>> violationsByFile(
  Iterable<ResultViolation> violations,
) {
  final byFile = <String, List<ResultViolation>>{};
  for (final violation in sortedByKey(violations, (each) => each.file)) {
    (byFile[violation.file] ??= []).add(violation);
  }
  for (final inFile in byFile.values) {
    inFile.sort(_compareViolations);
  }
  return byFile;
}

/// In source order, whatever the tier.
int _compareViolations(ResultViolation a, ResultViolation b) {
  final byPlace = compareRanges(a.range, b.range);
  return byPlace != 0 ? byPlace : a.rule.compareTo(b.rule);
}

/// The order of [a] and [b] in their file: by line, and by column on a
/// line.
int compareRanges(ViolationRange a, ViolationRange b) {
  final byLine = a.startLine.compareTo(b.startLine);
  return byLine != 0 ? byLine : a.startColumn.compareTo(b.startColumn);
}

/// [items] in the order of what [key] gives for each.
List<T> sortedByKey<T>(Iterable<T> items, String Function(T) key) =>
    items.toList()..sort((a, b) => key(a).compareTo(key(b)));

String _location(ViolationRange range) =>
    '${range.startLine}:${range.startColumn}';

/// How wide the widest place of [ranges] is, as a row writes it.
int widthOfPlaces(Iterable<ViolationRange> ranges) => ranges
    .map((range) => _location(range).length)
    .fold(0, (widest, width) => width > widest ? width : widest);

/// The place of [range] as a row writes it: the line and the column where
/// it starts, [width] wide.
String placeOf(ViolationRange range, int width) =>
    _location(range).padRight(width);

/// What a line starts with that stands below the name in a row whose
/// place is [width] wide.
String belowTheName(int width) => ' ' * (width + _besideThePlace);

/// How wide the widest place of [violations] is, as a row writes it,
/// among those that have a place: a violation of its file as a whole has
/// none.
int widthOfPlacesOf(Iterable<ResultViolation> violations) => widthOfPlaces([
  for (final violation in violations)
    if (!violation.isOfWholeFile) violation.range,
]);

/// What the row of [violation] writes between its mark and its name: its
/// place, [width] wide, and the two spaces after it; nothing for a
/// violation of its file as a whole, a file that is not Dart source and
/// has no line.
String placeInRowOf(ResultViolation violation, int width) =>
    violation.isOfWholeFile ? '' : '${placeOf(violation.range, width)}  ';

/// What a line starts with that stands below the name in the row of
/// [violation], whose place is [width] wide where it has one.
String belowTheNameOf(ResultViolation violation, int width) =>
    violation.isOfWholeFile ? _beforeTheName : belowTheName(width);

/// What a row without a place writes before its name: two spaces, the
/// mark and a space.
const _beforeTheName = '    ';

/// The characters of a row before its name that are not its place: two
/// spaces, the mark and a space before the place, and two spaces after
/// it.
const _besideThePlace = 6;
