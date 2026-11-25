import 'package:meta/meta.dart';

/// The line coverage of one file of the project, by a coverage report.
@immutable
final class FileCoverage {
  /// Creates the coverage of [path].
  FileCoverage({
    required this.path,
    required Set<int> coverable,
    required Set<int> covered,
    required Set<int> ignored,
    required this.inReport,
    required this.stale,
  }) : coverable = Set.unmodifiable(coverable),
       covered = Set.unmodifiable(covered),
       ignored = Set.unmodifiable(ignored);

  /// The file, by its path relative to the project root with forward
  /// slashes.
  final String path;

  /// The coverable lines of the file that count, each by its number counted
  /// from one: those the report counts, or for a file it does not list
  /// those assay counts itself, without the lines that coverage-ignore
  /// comments take out.
  final Set<int> coverable;

  /// The lines of [coverable] that ran: those the report counts a hit of.
  /// None of a file the report does not list.
  final Set<int> covered;

  /// The coverable lines that coverage-ignore comments take out, by the
  /// report's count or assay's own, whichever counts the line: so the
  /// number does not depend on whether the program that wrote the report
  /// honoured the comments.
  final Set<int> ignored;

  /// Whether the report lists the file. One it does not list was loaded by
  /// no test, or taken out whole by a coverage-ignore comment.
  final bool inReport;

  /// Whether the report is older than the file: the file was modified after
  /// the report was written, or the report counts a line past its end. What
  /// the report says of such a file is not what it holds now.
  final bool stale;

  /// The number of coverable lines and of covered ones.
  CoverageCount get count =>
      CoverageCount(coverable: coverable.length, covered: covered.length);
}

/// A number of coverable lines and how many of them ran.
@immutable
final class CoverageCount {
  /// Creates the count of [covered] lines out of [coverable] ones.
  const CoverageCount({required this.coverable, required this.covered});

  /// The sum of [counts].
  factory CoverageCount.sum(Iterable<CoverageCount> counts) => CoverageCount(
    coverable: counts.fold(0, (sum, count) => sum + count.coverable),
    covered: counts.fold(0, (sum, count) => sum + count.covered),
  );

  /// The number of coverable lines.
  final int coverable;

  /// The number of coverable lines that ran.
  final int covered;

  /// The share of the coverable lines that ran, in percent rounded down to
  /// one decimal; `null` when there is no coverable line.
  ///
  /// It is for showing: a decision compares the two numbers themselves.
  /// Rounded down, a share never shows a threshold of at most one decimal
  /// reached that it falls short of: 1599 of 2000 lines are 79.9%, not
  /// 80.0%, and only every line run is 100.0%.
  double? get percent => coverable == 0
      ? null
      : (covered * _whole * _tenths ~/ coverable) / _tenths;

  /// A whole in percent.
  static const _whole = 100;

  /// The parts of a percent that [percent] is rounded down to: tenths.
  static const _tenths = 10;

  @override
  bool operator ==(Object other) =>
      other is CoverageCount &&
      other.coverable == coverable &&
      other.covered == covered;

  @override
  int get hashCode => Object.hash(coverable, covered);

  @override
  String toString() => '$covered of $coverable';
}
