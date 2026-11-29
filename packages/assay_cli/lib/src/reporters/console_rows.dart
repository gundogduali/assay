/// How the console reporter sets the rows of a file: the order of the
/// violations, and what the gate says of each.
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

/// What the gate says of [violation] of [result] in particular, in its
/// row: that the baseline knows it, and on a change, for a violation in a
/// changed file that fails the gate, blocking or advisory where the gate
/// fails on advisory violations, that it blocks all the same; and that a
/// fix removes it.
List<String> marksOf(ResultViolation violation, AssayResult result) {
  final known = result.inBaseline.contains(violation.fingerprint);
  final blocksAllTheSame =
      result.scope == ResultScope.changed &&
      result.blocks(violation) &&
      !violation.source.isWholeProject;
  return [
    if (known && blocksAllTheSame)
      inBaselineOfChangedFile
    else if (known)
      inBaseline,
    if (violation.fixAvailable) fixAvailable,
  ];
}
