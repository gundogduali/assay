/// How the console reporter sets the rows of a file: the order of the
/// violations, and the place each row starts with.
library;

import 'package:assay/assay.dart';
import 'package:assay_cli/src/reporters/gate_text.dart';
import 'package:assay_cli/src/result/result.dart';
import 'package:assay_cli/src/result/result_violation.dart';
import 'package:assay_cli/src/result/verdict.dart';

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

/// The characters of a row before its name that are not its place: two
/// spaces, the mark and a space before the place, and two spaces after
/// it.
const _besideThePlace = 6;

/// What the gate says of [violation] of [result] in particular, in its
/// row: that the baseline knows it, and on a change, for a blocking
/// violation in a changed file, that it blocks all the same; and that a
/// fix removes it.
List<String> marksOf(ResultViolation violation, AssayResult result) {
  final known = result.inBaseline.contains(violation.fingerprint);
  final blocksAllTheSame =
      result.scope == ResultScope.changed &&
      violation.tier == Tier.blocking &&
      !violation.source.isWholeProject;
  return [
    if (known && blocksAllTheSame)
      inBaselineOfChangedFile
    else if (known)
      inBaseline,
    if (violation.fixAvailable) fixAvailable,
  ];
}
